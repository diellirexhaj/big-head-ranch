extends Control
## The map screen (M) - ui1 seat, built to docs/full/ART_UI_PLAN.md section 6 (mock: art_mock_map.png).
## One full-screen Control. The heavy map (picture, water, areas, roads, buildings) is drawn ONCE in metres on a
## Node2D that is only moved and scaled while you drag (re-drawn when the zoom changes); markers, route and
## labels are drawn in screen pixels on a layer above it. Works on today's map and on Evergreen Valley
## (MapData answers both). Nothing runs while the map is closed (the screen is freed).

const UiKit := preload("res://scripts/ui/ui_kit.gd")
const MapData := preload("res://scripts/ext/playui/map_data.gd")
const MapPins := preload("res://scripts/ext/playui/map_pins.gd")
const MapCard := preload("res://scripts/ext/playui/map_card.gd")

const WATER := Color("#9fb8c8")
const WATER_EDGE := Color("#6f8ea3")
const LAND_A := Color("#cfd8c0")
const LAND_B := Color("#eef0e6")
const BLD := Color("#c9bb9f")
const FEAT := Color("#d9d0bd")
const STEP := 1.25
const MIN_MPP := 0.35                # nearest zoom, metres per pixel (spec 6.3)
const FIRST_MPP := 3.0               # the first opening: about 3 m per pixel (spec 6.8)

static var last_mpp := -1.0          # the zoom it had last time (kept while the game runs)
static var chips: Array = ["all"]    # chosen filter chips (also kept in Settings.map_chips)

var center := Vector2.ZERO           # metres at the middle of the screen
var mpp := 3.0                       # metres per screen pixel
var _ease := {}                      # zoom / move easing {from_mpp, to_mpp, from_c, to_c, anchor_w, anchor_s, t, dur}
var _glide := Vector2.ZERO           # pixels per second after a drag
var _glide_t := 0.0
var _press := false
var _dragging := false
var _press_at := Vector2.ZERO
var _vel := Vector2.ZERO
var _sel: Dictionary = {}
var _hover: Dictionary = {}
var _hits: Array = []                # [screen pos, radius, marker]
var _base: Node2D
var _base_draw: _Layer
var _drawn_mpp := -1.0
var _drawn_tier := -1
var _over: _Ctl
var _ui: Control
var _title: Label
var _valley: Label
var _chip_row: HBoxContainer
var _more: Button
var _more_list: PanelContainer
var _search: LineEdit
var _search_chip: Control
var _results: _Ctl
var _res: Array = []
var _res_pick := 0
var _card: PanelContainer
var _card_for := ""
var _hints: HBoxContainer
var _f_head: Font
var _f_body: Font
var _f_bold: Font
var _t_live := 0.0
var _pins_seen := -1
var _cursor := Vector2.INF           # pad cursor (screen)
var _pad_used := false
var _k := 1.0
var _land_tex: Texture2D = null


class _Layer extends Node2D:
	var fn: Callable

	func _draw() -> void:
		if fn.is_valid():
			fn.call(self)


class _Ctl extends Control:
	var fn: Callable

	func _draw() -> void:
		if fn.is_valid():
			fn.call(self)


## One filter chip: draws itself (spec 6.2); a Button so hover, focus and click come for free.
class _Chip extends Button:
	var id := ""
	var word := ""
	var count := 0
	var on := false
	var fh: Font
	var fs := 16
	var fsc := 14
	var k := 1.0

	func setup() -> void:
		flat = true
		focus_mode = Control.FOCUS_ALL
		text = ""
		var e := StyleBoxEmpty.new()
		for s in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(s, e)
		var w := 14.0 * k + 20.0 * k + 8.0 * k + fh.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 14.0 * k
		if count >= 0:
			w += 6.0 * k + fh.get_string_size(str(count), HORIZONTAL_ALIGNMENT_LEFT, -1, fsc).x
		custom_minimum_size = Vector2(round(w), round(36.0 * k))
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button_down.connect(func() -> void: scale = Vector2(0.97, 0.97))
		button_up.connect(func() -> void:
			var tw := create_tween()
			tw.tween_property(self, "scale", Vector2.ONE, 0.08))
		resized.connect(func() -> void: pivot_offset = size * 0.5)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var rad := int(size.y * 0.5)
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(rad)
		sb.anti_aliasing = true
		var hov := is_hovered()
		if on:
			sb.bg_color = UiKit.INK
			sb.border_color = UiKit.INK
			sb.set_border_width_all(2)
		else:
			sb.bg_color = UiKit.PAPER2
			sb.border_color = UiKit.INK if hov else UiKit.LINE
			sb.set_border_width_all(2)
		draw_style_box(sb, r)
		if has_focus():
			var f := StyleBoxFlat.new()
			f.draw_center = false
			f.set_corner_radius_all(rad + 5)
			f.border_color = UiKit.GOLD
			f.set_border_width_all(3)
			f.anti_aliasing = true
			draw_style_box(f, r.grow(5.0))
		var col := UiKit.PAPER if on else UiKit.INK2
		if hov and not on:
			col = UiKit.INK
		var x := 14.0 * k
		var g := 20.0 * k
		UiGlyph.draw(self, MapData.CHIP_GLYPH.get(id, "dot"), Rect2(x, (size.y - g) * 0.5, g, g), col)
		x += g + 8.0 * k
		var base := (size.y + fh.get_ascent(fs) - fh.get_descent(fs)) * 0.5
		draw_string(fh, Vector2(x, base), word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		x += fh.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 6.0 * k
		if count >= 0:
			draw_string(fh, Vector2(x, base), str(count), HORIZONTAL_ALIGNMENT_LEFT, -1, fsc,
				Color(UiKit.PAPER, 0.7) if on else UiKit.INK2)


# ================================================================================================ build
func _ready() -> void:
	name = "MapView"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # in the tree already: offsets too, or it keeps size 0
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	_k = UiKit.k()
	_f_head = UiKit.font("head")
	_f_body = UiKit.font("body")
	_f_bold = UiKit.font("bold")
	if _f_body == null:
		_f_body = ThemeDB.fallback_font
	if _f_head == null:
		_f_head = _f_body
	if _f_bold == null:
		_f_bold = _f_body
	if "map_chips" in Settings and Settings.get("map_chips") is Array and not (Settings.get("map_chips") as Array).is_empty():
		chips = (Settings.get("map_chips") as Array).duplicate()
	MapData.ensure()
	_base = Node2D.new()
	add_child(_base)
	_base_draw = _Layer.new()
	_base_draw.fn = _draw_base
	_base.add_child(_base_draw)
	_over = _Ctl.new()
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.fn = _draw_over
	add_child(_over)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_build_bars()
	resized.connect(_layout)
	# open centred on you, at the zoom it had last time (first time: the middle tier)
	center = me()
	var b := MapData.bounds()
	if last_mpp < 0.0:
		last_mpp = FIRST_MPP
	mpp = clampf(last_mpp, MIN_MPP, _max_mpp())
	center = Vector2(clampf(center.x, b.position.x, b.end.x), clampf(center.y, b.position.y, b.end.y))
	_layout.call_deferred()
	grab_focus.call_deferred()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiKit.PAPER)


func _exit_tree() -> void:
	last_mpp = mpp
	if _more and is_instance_valid(_more) and _more.get_parent() == null:
		_more.free()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _fit_mpp() -> float:
	var b := MapData.bounds()
	var s := size if size.x > 100.0 else Vector2(1600, 900)
	return maxf(b.size.x / maxf(1.0, s.x - 48.0), b.size.y / maxf(1.0, s.y - 140.0 * _k))


## The farthest zoom: the whole valley fills about 90 % of the height (or of the width, if that is tighter).
func _max_mpp() -> float:
	var b := MapData.bounds()
	var s := size if size.x > 100.0 else Vector2(1600, 900)
	return maxf(MIN_MPP, maxf(b.size.y / (s.y * 0.9), b.size.x / (s.x * 0.94)))


## 0 far (over 5 m/px: areas, towns, highways), 1 middle (1.6 - 5: + streets, shops, fun, work), 2 near (under 1.6:
## + doors, chores, buildings, street names). Spec 6.3.
func tier() -> int:
	if mpp > 5.0:
		return 0
	if mpp >= 1.6:
		return 1
	return 2


func _build_bars() -> void:
	var k := _k
	_title = _halo_label("Map", int(32 * k), UiKit.INK, _f_head, 6)
	_ui.add_child(_title)
	_valley = _halo_label(MapData.valley_name(), int(16 * k), UiKit.INK2, _f_body, 6)
	_ui.add_child(_valley)
	_chip_row = HBoxContainer.new()
	_chip_row.add_theme_constant_override("separation", int(8 * k))
	_ui.add_child(_chip_row)
	_more = _make_chip("more", "More", -1)
	_more.pressed.connect(_toggle_more)
	# the search field (spec 6.1): cream pill, the search glyph left, the "/" key chip right
	_search = LineEdit.new()
	_search.placeholder_text = "Search places"
	_search.custom_minimum_size = Vector2(round(280 * k), round(36 * k))
	var sb := UiKit.box(UiKit.CREAM, UiKit.LINE, 2, int(18 * k), int(40 * k), 0)
	sb.content_margin_right = int(40 * k)
	var sbf := sb.duplicate() as StyleBoxFlat
	sbf.border_color = UiKit.INK
	_search.add_theme_stylebox_override("normal", sb)
	_search.add_theme_stylebox_override("focus", sbf)
	_search.add_theme_font_override("font", _f_body)
	_search.add_theme_font_size_override("font_size", int(16 * k))
	_search.add_theme_color_override("font_color", UiKit.INK)
	_search.add_theme_color_override("font_placeholder_color", UiKit.INK2)
	_search.add_theme_color_override("caret_color", UiKit.INK)
	_search.add_theme_color_override("selection_color", Color(UiKit.GOLD, 0.35))
	_search.text_changed.connect(_on_search)
	_search.focus_entered.connect(func() -> void:
		_search.queue_redraw()
		_on_search(_search.text))
	_search.focus_exited.connect(func() -> void: _search.queue_redraw())
	_ui.add_child(_search)
	var ring := _Ctl.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.fn = func(c: Control) -> void:
		var g := 18.0 * _k
		UiGlyph.draw(c, "search", Rect2(14.0 * _k, (c.size.y - g) * 0.5, g, g), UiKit.INK2)
		if _search.has_focus():
			var f := StyleBoxFlat.new()
			f.draw_center = false
			f.set_corner_radius_all(int(c.size.y * 0.5) + 4)
			f.border_color = UiKit.GOLD
			f.set_border_width_all(3)
			f.anti_aliasing = true
			c.draw_style_box(f, Rect2(Vector2.ZERO, c.size).grow(4.0))
	_search.add_child(ring)
	_search.draw.connect(func() -> void: ring.queue_redraw())
	_search_chip = UiKit.key("/")
	_search_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_search.add_child(_search_chip)
	_results = _Ctl.new()
	_results.fn = _draw_results
	_results.visible = false
	_results.mouse_filter = Control.MOUSE_FILTER_STOP
	_results.gui_input.connect(_results_input)
	_ui.add_child(_results)
	# key hints, bottom right
	_hints = HBoxContainer.new()
	_hints.add_theme_constant_override("separation", int(16 * k))
	_hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_hints)
	_fill_hints()


func _halo_label(t: String, fs: int, col: Color, f: Font, halo: int) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", UiKit.PAPER)
	l.add_theme_constant_override("outline_size", int(halo * _k))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _fill_hints() -> void:
	for c in _hints.get_children():
		c.queue_free()
	var rows: Array = [["Drag", "move"], ["Wheel", "zoom"], ["RMB", "pin"], ["Home", "you"], ["Esc", "close"]]
	if _pad_used:
		rows = [["L", "cursor"], ["LT RT", "zoom"], ["X", "pin"], ["A", "open"], ["B", "close"]]
	for r: Array in rows:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", int(6 * _k))
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var chip := UiKit.key(String(r[0]))
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(chip)
		h.add_child(_halo_label(String(r[1]), int(14 * _k), UiKit.INK, _f_body, 6))
		_hints.add_child(h)


func _make_chip(id: String, word: String, n: int) -> _Chip:
	var c := _Chip.new()
	c.id = id
	c.word = word
	c.count = n
	c.fh = _f_body
	c.k = _k
	c.fs = int(16 * _k)
	c.fsc = int(14 * _k)
	c.setup()
	return c


func _chip_count(id: String) -> int:
	match id:
		"friends":
			return _friends().size()
		"pins":
			return MapPins.mine().size()
		"story":
			return _story().size()
	return MapData.count(id)


## Lays the bars out for the window (spec 6.1): chips that do not fit fold into "More".
func _layout() -> void:
	if size.x < 10.0:
		return
	var k := _k
	var m := 24.0 * k
	_title.position = Vector2(m, 14.0 * k - 4.0 * k)
	_title.size = _title.get_combined_minimum_size()
	var tb := _title.position.y + _f_head.get_ascent(int(32 * k)) + 3.0 * k
	_valley.size = _valley.get_combined_minimum_size()
	_valley.position = Vector2(_title.position.x + _title.size.x + 12.0 * k, tb - _f_body.get_ascent(int(16 * k)) - 3.0 * k)
	_search.size = _search.custom_minimum_size
	_search.position = Vector2(size.x - m - _search.size.x, 20.0 * k)
	var cs := _search_chip.get_combined_minimum_size()
	_search_chip.position = Vector2(_search.size.x - cs.x - 10.0 * k, (_search.size.y - cs.y) * 0.5)
	_search_chip.size = cs
	var x0 := _valley.position.x + _valley.size.x + 32.0 * k
	var room := _search.position.x - 16.0 * k - x0
	for c in _chip_row.get_children():
		_chip_row.remove_child(c)
		if c != _more:
			c.queue_free()
	var all: Array = []
	for id: String in MapData.CHIPS:
		var c := _make_chip(id, MapData.CHIP_WORD[id], _chip_count(id))
		c.on = chips.has(id)
		c.pressed.connect(_toggle_chip.bind(id))
		all.append(c)
	var used := 0.0
	var gap := 8.0 * k
	var more_w := _more.custom_minimum_size.x
	var folded: Array = []
	for i in all.size():
		var c: _Chip = all[i]
		var need := c.custom_minimum_size.x + (gap if used > 0.0 else 0.0)
		var rest_need := more_w + gap if i < all.size() - 1 else 0.0
		if folded.is_empty() and used + need + rest_need <= room:
			_chip_row.add_child(c)
			used += need
		else:
			folded.append(c)
	if not folded.is_empty():
		_more.on = false
		var info: Array = []
		for c: _Chip in folded:
			if c.on:
				_more.on = true
			info.append([c.id, c.word, c.count])
			c.free()   # never shown in the row: only its words go into the "More" list
		_chip_row.add_child(_more)
		_more.set_meta("folded", info)
	_chip_row.position = Vector2(x0, 20.0 * k)
	_chip_row.size = _chip_row.get_combined_minimum_size()
	var hs := _hints.get_combined_minimum_size()
	_hints.size = hs
	_hints.position = Vector2(size.x - m - hs.x, size.y - 20.0 * k - hs.y)
	if _more_list and is_instance_valid(_more_list):
		_more_list.queue_free()
		_more_list = null
	_place_card()
	_results_layout()
	mpp = clampf(mpp, MIN_MPP, _max_mpp())
	_clamp_center()
	_base_xf()
	_over.queue_redraw()


func _toggle_more() -> void:
	if _more_list and is_instance_valid(_more_list):
		_more_list.queue_free()
		_more_list = null
		return
	var folded: Array = _more.get_meta("folded", [])
	_more_list = PanelContainer.new()
	_more_list.add_theme_stylebox_override("panel", UiKit.box(UiKit.PAPER, UiKit.INK, 2, int(10 * _k), int(8 * _k), int(8 * _k)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(6 * _k))
	_more_list.add_child(v)
	for row: Array in folded:
		var c2 := _make_chip(String(row[0]), String(row[1]), int(row[2]))
		c2.on = chips.has(String(row[0]))
		c2.pressed.connect(_toggle_chip.bind(String(row[0])))
		v.add_child(c2)
	_ui.add_child(_more_list)
	_more_list.position = _chip_row.position + _more.position + Vector2(0, _more.size.y + 6.0 * _k)
	_more_list.size = _more_list.get_combined_minimum_size()
	if _more_list.position.x + _more_list.size.x > size.x - 8.0:
		_more_list.position.x = size.x - 8.0 - _more_list.size.x
	if v.get_child_count() > 0:
		(v.get_child(0) as Control).grab_focus()


func _toggle_chip(id: String) -> void:
	if id == "all":
		chips = ["all"]
	else:
		chips.erase("all")
		if chips.has(id):
			chips.erase(id)
		else:
			chips.append(id)
		if chips.is_empty():
			chips = ["all"]
	if "map_chips" in Settings:
		Settings.set("map_chips", chips.duplicate())
	var keep_more := _more_list != null and is_instance_valid(_more_list)
	_layout()
	if keep_more:
		_toggle_more()
	_drawn_mpp = -1.0
	_base_xf()
	_over.queue_redraw()


func shows(chip: String) -> bool:
	return chips.has("all") or chips.has(chip)


# ================================================================================================ helpers
func w2s(p: Vector2) -> Vector2:
	return size * 0.5 + (p - center) / mpp


func s2w(s: Vector2) -> Vector2:
	return center + (s - size * 0.5) * mpp


## Where you are on the map (the car you drive; a shop's door while you are inside it).
func me() -> Vector2:
	var p := get_tree().get_first_node_in_group("local_player") as Player
	if p == null:
		return Vector2.ZERO
	return _valley_pos(p)


func _valley_pos(p: Player) -> Vector2:
	var body: Node3D = p.seat_vehicle if p.seat_vehicle is Node3D else p
	var g := body.global_position
	var shop := StoreInteriors.room_of(g)
	if shop != "":
		g = StoreInteriors.outside(shop)
	return Vector2(g.x, g.z)


func _friends() -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("players"):
		var pl := n as Player
		if pl == null or pl.is_local:
			continue
		var doing := "On foot"
		if pl.seat_vehicle is Node3D:
			var vt := String(pl.seat_vehicle.get("vtype")) if "vtype" in pl.seat_vehicle else "car"
			doing = "Riding the %s" % vt.replace("_", " ")
		out.append({"type": "friend", "peer": pl.peer_id, "name": pl.display_name if pl.display_name != "" else Net.player_name(pl.peer_id),
			"pos": _valley_pos(pl), "col": MapData.player_col(pl.peer_id), "doing": doing, "track_id": "friend_%d" % pl.peer_id})
	return out


## The story's targets: the story seat's pins, else today's job targets.
func _story() -> Array:
	var out: Array = []
	if StoryExt.ON:
		for r: Dictionary in StoryExt.pins():
			if String(r.get("kind", "story")) == "story" and r.get("pos") is Vector2:
				out.append({"type": "story", "title": String(r.get("title", "Story")), "pos": r.pos,
					"track_id": "story_" + String(r.get("id", "")), "line": String(r.get("line", ""))})
	if out.is_empty():
		var w := get_tree().get_first_node_in_group("world")
		if w and w.has_method("mission_targets"):
			var i := 0
			for t: Array in w.mission_targets():
				var tp: Vector3 = t[1]
				out.append({"type": "story", "title": String(t[0]), "pos": Vector2(tp.x, tp.z), "track_id": "story_job%d" % i, "line": ""})
				i += 1
	return out


func tracked_id() -> String:
	if NavExt.hud and is_instance_valid(NavExt.hud) and NavExt.hud.tracking():
		return NavExt.hud.dest_id
	return ""


# ================================================================================================ the cached base
func _base_xf() -> void:
	if size.x < 10.0:
		return
	var t := tier()
	if _drawn_mpp < 0.0 or absf(mpp / _drawn_mpp - 1.0) > 0.03 or t != _drawn_tier:
		_drawn_mpp = mpp
		_drawn_tier = t
		_base_draw.queue_redraw()
	_base.scale = Vector2(1.0 / mpp, 1.0 / mpp)
	_base.position = (size * 0.5 - center / mpp).round()


## The painted land under the new map: soft sage and snow (a native noise texture, made once per opening).
func _land() -> Texture2D:
	if _land_tex == null:
		var n := FastNoiseLite.new()
		n.seed = 7
		n.frequency = 0.012
		n.fractal_octaves = 3
		var g := Gradient.new()
		g.set_color(0, LAND_A)
		g.set_color(1, LAND_B)
		g.set_offset(0, 0.35)
		g.set_offset(1, 0.75)
		var nt := NoiseTexture2D.new()
		nt.width = 256
		nt.height = 256
		nt.noise = n
		nt.color_ramp = g
		nt.changed.connect(func() -> void:
			if is_instance_valid(_base_draw):
				_base_draw.queue_redraw())
		_land_tex = nt
	return _land_tex


## Drawn in metres (the node is scaled by 1 / mpp): only when the zoom changes, never while dragging.
func _draw_base(c: Node2D) -> void:
	var px := _drawn_mpp
	var t := _drawn_tier
	if px <= 0.0:
		return   # not placed yet (the first frame): _base_xf() draws it
	var b := MapData.bounds()
	var w := get_tree().get_first_node_in_group("world")
	var tex: Texture2D = w.get("map_texture") if w and not MapData.new_map() and "map_texture" in w else null
	if tex:
		c.draw_texture_rect(tex, b, false)
		c.draw_rect(b, Color(UiKit.PAPER, 0.42))   # a wash: the picture stays, the pins and roads read on it
	else:
		c.draw_texture_rect(_land(), b, false)
	# water
	for wa: Dictionary in MapData.water():
		if wa.has("poly"):
			var poly: PackedVector2Array = wa.poly
			c.draw_colored_polygon(poly, WATER)
			var ring := poly.duplicate()
			ring.append(poly[0])
			c.draw_polyline(ring, WATER_EDGE, 1.5 * px, true)
		else:
			c.draw_polyline(wa.line, WATER_EDGE, maxf(float(wa.w), 2.0 * px) + 3.0 * px, true)
			c.draw_polyline(wa.line, WATER, maxf(float(wa.w), 2.0 * px), true)
	for f: Dictionary in MapData.features():
		if f.has("poly"):
			c.draw_colored_polygon(f.poly, FEAT)
		else:
			c.draw_polyline(f.line, FEAT, maxf(float(f.w), 2.0 * px), true)
	# buildings (near only)
	if t >= 2:
		for bp: PackedVector2Array in MapData.buildings():
			c.draw_colored_polygon(bp, BLD)
	# area outlines: dashed INK2, fill ink 4 %
	for a: Dictionary in MapData.areas():
		var poly2: PackedVector2Array = a.poly
		if poly2.size() < 3:
			continue
		if not a.has("fill_ok"):
			a.fill_ok = Geometry2D.triangulate_polygon(poly2).size() > 0
		if bool(a.fill_ok):
			c.draw_colored_polygon(poly2, Color(UiKit.INK, 0.04))
		for i in poly2.size():
			c.draw_dashed_line(poly2[i], poly2[(i + 1) % poly2.size()], Color(UiKit.INK2, 0.9), 2.0 * px, 8.0 * px, true, true)
	# roads by rank: highway 5 px INK 85 %, main 3 px 70 %, street 1.5 px 55 % (middle and near), drives near only
	var spec := [[5.0, 0.85], [3.0, 0.7], [1.5, 0.55], [1.2, 0.4]]
	for rk in [3, 2, 1, 0]:
		if (rk == 2 and t < 1) or (rk == 3 and t < 2):
			continue
		var s: Array = spec[rk]
		for r: Dictionary in MapData.roads():
			if int(r.rank) == rk:
				c.draw_polyline(r.pts, Color(UiKit.INK, float(s[1])), float(s[0]) * px * (1.15 if t == 2 else 1.0), true)


# ================================================================================================ the screen layer
func _halo_text(c: Control, f: Font, at: Vector2, t: String, fs: int, col: Color, halo: float, spacing := 0) -> void:
	if spacing > 0:
		var x := at.x
		for ch in t:
			c.draw_char_outline(f, Vector2(x, at.y), ch, fs, int(halo * 2.0), UiKit.PAPER)
			c.draw_char(f, Vector2(x, at.y), ch, fs, col)
			x += f.get_char_size(ch.unicode_at(0), fs).x + spacing
		return
	c.draw_string_outline(f, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(halo * 2.0), UiKit.PAPER)
	c.draw_string(f, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _text_w(f: Font, t: String, fs: int, spacing := 0) -> float:
	return f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + float(spacing * maxi(0, t.length() - 1))


func _draw_over(c: Control) -> void:
	_hits.clear()
	var k := _k
	var view := Rect2(Vector2.ZERO, size).grow(30.0 * k)
	var t := tier()
	var placed: Array[Rect2] = []
	# keep the bars clear of labels
	placed.append(Rect2(0, 0, size.x, 64.0 * k))
	placed.append(Rect2(0, size.y - 64.0 * k, size.x, 64.0 * k))
	if _card and is_instance_valid(_card) and _card.visible:
		placed.append(Rect2(_card.position, _card.size).grow(8.0))
	# 5. the route (gold on ink), with the dotted last stretch and the direction chevrons
	_draw_route(c)
	# the markers' spots first, so names are never written over a pin
	var kr := 16.0 * k
	for p0: Dictionary in MapData.places():
		if shows(String(p0.chip)) and int(p0.tier) <= t:
			var q0 := w2s(p0.pos)
			if view.has_point(q0):
				placed.append(Rect2(q0 - Vector2(kr, kr), Vector2(kr, kr) * 2.0))
	placed.append(Rect2(w2s(me()) - Vector2(kr, kr), Vector2(kr, kr) * 2.0))
	# labels: towns always, areas far / middle, streets near (dropped when they would overlap)
	for a: Dictionary in MapData.areas():
		var town := String(a.kind) == "town"
		if not town and t == 2:
			continue
		var at := w2s(a.at)
		if not view.has_point(at):
			continue
		var fs := int((28.0 if town else 20.0) * k)
		var sp := int(2 * k) if town else 0
		var tw := _text_w(_f_head, String(a.name), fs, sp)
		var r := Rect2(at - Vector2(tw * 0.5, fs * 0.5), Vector2(tw, fs))
		if _clash(r, placed):
			continue
		placed.append(r)
		_halo_text(c, _f_head, Vector2(r.position.x, at.y + fs * 0.3), String(a.name), fs, UiKit.INK if town else UiKit.INK2, 4.0 * k if town else 3.0 * k, sp)
	if t == 2:
		for st: Dictionary in MapData.streets():
			var at2 := w2s(st.at)
			if not view.has_point(at2):
				continue
			var fs2 := int(14 * k)
			var tw2 := _text_w(_f_body, String(st.name), fs2)
			var r2 := Rect2(at2 - Vector2(tw2 * 0.5, fs2 * 0.6), Vector2(tw2, fs2 * 1.2))
			if _clash(r2, placed):
				continue
			placed.append(r2)
			_halo_text(c, _f_body, Vector2(r2.position.x, at2.y + fs2 * 0.35), String(st.name), fs2, UiKit.INK2, 3.0 * k)
	# vignette (edges ink 18 %, 120 px)
	var vw := 120.0 * k
	var clear := Color(UiKit.INK, 0.0)
	var dark := Color(UiKit.INK, 0.18)
	_grad(c, Rect2(0, 0, size.x, vw), dark, clear, true)
	_grad(c, Rect2(0, size.y - vw, size.x, vw), clear, dark, true)
	_grad(c, Rect2(0, 0, vw, size.y), dark, clear, false)
	_grad(c, Rect2(size.x - vw, 0, vw, size.y), clear, dark, false)
	# 6. place pins (clustered), story, 7. your pins, friends' pins, 8. friends, 9. you
	var tid := tracked_id()
	var marks: Array = []
	for p: Dictionary in MapData.places():
		if not shows(String(p.chip)):
			continue
		var ptier := int(p.tier)
		if ptier > t and not (t == 0 and not chips.has("all") and ptier <= 1):
			continue
		var sp2 := w2s(p.pos).round()
		if not view.has_point(sp2):
			continue
		marks.append({"type": "place", "place": p, "pos": p.pos, "s": sp2, "track_id": "map_" + String(p.id) if String(p.task) == "" else String(p.task)})
	# clusters: places closer than 28 px merge (story, friends, you and pins never do)
	var groups: Array = []
	for m: Dictionary in marks:
		var joined := false
		for g: Dictionary in groups:
			if (g.s as Vector2).distance_to(m.s) < 28.0 * k:
				(g.items as Array).append(m)
				joined = true
				break
		if not joined:
			groups.append({"s": m.s, "items": [m]})
	var tag: Dictionary = {}
	for g: Dictionary in groups:
		var items: Array = g.items
		if items.size() == 1 or t == 2 and _all_same_spot(items):
			var m: Dictionary = items[0]
			var on_sel := _same(m, _sel)
			var on_hov := _same(m, _hover)
			_place_pin(c, m.s, String(m.place.glyph), on_sel or on_hov, on_sel, String(m.track_id) == tid)
			_hits.append([m.s, 16.0 * k, m])
			if on_hov or on_sel:
				tag = {"s": m.s, "text": String(m.place.name), "dy": 16.0 * k}
		else:
			var cs := Vector2.ZERO
			for m2: Dictionary in items:
				cs += m2.s
			cs = (cs / float(items.size())).round()
			var cm := {"type": "cluster", "s": cs, "n": items.size(), "pos": s2w(cs)}
			var hov := _same(cm, _hover)
			_shadow(c, cs, 16.0 * k)
			c.draw_circle(cs, (17.0 if hov else 16.0) * k, UiKit.INK)
			var ns := str(items.size())
			var nfs := int(14 * k)
			var nw := _text_w(_f_bold, ns, nfs)
			c.draw_string(_f_bold, cs + Vector2(-nw * 0.5, nfs * 0.36), ns, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, UiKit.PAPER)
			_hits.append([cs, 17.0 * k, cm])
	if shows("story"):
		for s: Dictionary in _story():
			var ss := w2s(s.pos).round()
			if not view.has_point(ss):
				continue
			s.s = ss
			var sel := _same(s, _sel)
			_shadow(c, ss, 16.0 * k)
			c.draw_circle(ss, 16.0 * k, UiKit.GOLD)
			c.draw_arc(ss, 16.0 * k, 0.0, TAU, 40, UiKit.INK, 2.0 * k, true)
			if sel:
				c.draw_arc(ss, 20.0 * k, 0.0, TAU, 40, UiKit.INK, 3.0 * k, true)
			var gs := 18.0 * k
			UiGlyph.draw(c, "story", Rect2(ss - Vector2(gs, gs) * 0.5, Vector2(gs, gs)), UiKit.INK)
			_hits.append([ss, 18.0 * k, s])
			if _same(s, _hover) or sel:
				tag = {"s": ss, "text": String(s.title), "dy": 18.0 * k}
	var my_name := Net.player_name(Net.my_id())
	if shows("friends"):
		for nm: String in MapPins.pins:
			if nm == my_name:
				continue
			for pn: Dictionary in MapPins.of_name(nm):
				var fs3 := w2s(pn.pos).round()
				if view.has_point(fs3):
					_teardrop(c, fs3, MapData.name_col(nm), 0.7 * k, false)
					var fm := {"type": "pin", "slot": int(pn.slot), "pos": pn.pos, "owner": nm, "mine": false, "s": fs3,
						"track_id": "pin_%s_%d" % [nm, int(pn.slot)]}
					_hits.append([fs3 + Vector2(0, -14.0 * k), 12.0 * k, fm])
					if _same(fm, _hover):
						tag = {"s": fs3, "text": "%s's pin" % nm, "dy": 26.0 * k}
	if shows("pins"):
		for pn2: Dictionary in MapPins.mine():
			var ps := w2s(pn2.pos).round()
			if not view.has_point(ps):
				continue
			var pm := {"type": "pin", "slot": int(pn2.slot), "pos": pn2.pos, "owner": my_name, "mine": true, "s": ps,
				"track_id": MapPins.track_id(int(pn2.slot))}
			var tracked := String(pm.track_id) == tid
			if tracked:
				c.draw_arc(ps, 10.0 * k, 0.0, TAU, 32, UiKit.GOLD, 3.0 * k, true)
			_teardrop(c, ps, MapData.player_col(Net.my_id()), k, _same(pm, _sel))
			_hits.append([ps + Vector2(0, -19.0 * k), 14.0 * k, pm])
			if _same(pm, _hover) or _same(pm, _sel):
				var nfs2 := int(14 * k)
				var num := str(int(pn2.slot) + 1)
				_halo_text(c, _f_bold, ps + Vector2(-_text_w(_f_bold, num, nfs2) * 0.5, -34.0 * k), num, nfs2, UiKit.INK, 3.0 * k)
	if shows("friends"):
		for f: Dictionary in _friends():
			var fsp := w2s(f.pos).round()
			if not view.has_point(fsp):
				continue
			f.s = fsp
			var hv := _same(f, _hover)
			var rr := (8.0 if hv else 7.0) * k
			c.draw_circle(fsp, rr + 2.0 * k, UiKit.PAPER)
			c.draw_circle(fsp, rr, f.col)
			var nfs3 := int(14 * k)
			var nm2 := String(f.name)
			_halo_text(c, _f_bold, fsp + Vector2(-_text_w(_f_bold, nm2, nfs3) * 0.5, rr + 6.0 * k + nfs3 * 0.8), nm2, nfs3, UiKit.INK, 3.0 * k)
			_hits.append([fsp, 12.0 * k, f])
	# 9. you: always on top, never hidden by a filter
	var p0 := get_tree().get_first_node_in_group("local_player") as Player
	if p0:
		var body: Node3D = p0.seat_vehicle if p0.seat_vehicle is Node3D else p0
		var fwd := -body.global_transform.basis.z
		var ang := atan2(fwd.z, fwd.x) + PI * 0.5
		var ms := w2s(me()).round()
		var tri := PackedVector2Array([Vector2(0, -12), Vector2(8, 8), Vector2(0, 3.5), Vector2(-8, 8)])
		for i in tri.size():
			tri[i] = ms + tri[i].rotated(ang) * k
		var edge := tri.duplicate()
		edge.append(tri[0])
		c.draw_polyline(edge, UiKit.INK, 6.0 * k, true)
		c.draw_polyline(edge, UiKit.PAPER, 4.0 * k, true)
		c.draw_colored_polygon(tri, MapData.player_col(Net.my_id()))
	# 10. the name tag of what the pointer is on
	if not tag.is_empty():
		_name_tag(c, tag.s, String(tag.text), float(tag.dy))
	# bottom left: compass and scale bar
	_draw_compass_scale(c)
	if _cursor != Vector2.INF and _pad_used:
		c.draw_arc(_cursor, 12.0 * k, 0.0, TAU, 32, UiKit.INK, 2.0 * k, true)
		c.draw_circle(_cursor, 3.0 * k, UiKit.GOLD)


func _clash(r: Rect2, placed: Array[Rect2]) -> bool:
	for q in placed:
		if q.intersects(r.grow(3.0)):
			return true
	return false


func _all_same_spot(items: Array) -> bool:
	return (items[0].s as Vector2).distance_to(items[-1].s) < 2.0


func _same(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty() or String(a.get("type", "")) != String(b.get("type", "")):
		return false
	match String(a.type):
		"place":
			return String(a.place.id) == String(b.place.id)
		"pin":
			return int(a.slot) == int(b.slot) and String(a.owner) == String(b.owner)
		"friend":
			return int(a.peer) == int(b.peer)
		"story":
			return String(a.track_id) == String(b.track_id)
		"cluster":
			return (a.s as Vector2).distance_to(b.s) < 1.0
	return false


func _grad(c: Control, r: Rect2, a: Color, b: Color, vertical: bool) -> void:
	var cols := PackedColorArray([a, a, b, b] if vertical else [a, b, b, a])
	c.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), cols)


func _shadow(c: Control, at: Vector2, r: float) -> void:
	c.draw_circle(at + Vector2(0, 2.0 * _k), r, Color(UiKit.INK, 0.25))


func _place_pin(c: Control, at: Vector2, glyph: String, big: bool, sel: bool, tracked: bool) -> void:
	var k := _k
	var r := (16.0 if big else 14.0) * k
	_shadow(c, at, r)
	c.draw_circle(at, r, UiKit.CREAM)
	c.draw_arc(at, r - 1.0 * k, 0.0, TAU, 40, UiKit.INK, 2.0 * k, true)
	if sel or tracked:
		c.draw_arc(at, 19.0 * k, 0.0, TAU, 40, UiKit.GOLD, 3.0 * k, true)
	var g := 20.0 * k   # the 24-unit glyph grid has a margin: a 20 px box draws a glyph about 16 px across
	UiGlyph.draw(c, glyph, Rect2(at - Vector2(g, g) * 0.5, Vector2(g, g)), UiKit.INK, 2.2)


## A pin: teardrop 22 x 30 (times s), its tip on the spot.
func _teardrop(c: Control, tip: Vector2, col: Color, s: float, sel: bool) -> void:
	var cc := tip + Vector2(0, -19.0 * s)
	var r := 11.0 * s
	var pts := PackedVector2Array([tip])
	var a0 := deg_to_rad(35.4)
	var a1 := deg_to_rad(-215.4)
	for i in 21:
		var a := lerpf(a0, a1, float(i) / 20.0)
		pts.append(cc + Vector2(cos(a), sin(a)) * r)
	var sh := pts.duplicate()
	for i in sh.size():
		sh[i] += Vector2(0, 2.0 * s)
	c.draw_colored_polygon(sh, Color(UiKit.INK, 0.22))
	c.draw_colored_polygon(pts, col)
	var edge := pts.duplicate()
	edge.append(pts[0])
	c.draw_polyline(edge, UiKit.INK, 2.0 * maxf(s, 0.8), true)
	c.draw_circle(cc, 4.0 * s, UiKit.PAPER)
	if sel:
		c.draw_arc(cc, r + 4.0 * s, 0.0, TAU, 32, UiKit.GOLD, 3.0 * maxf(s, 0.8), true)


func _name_tag(c: Control, at: Vector2, text: String, dy: float) -> void:
	var k := _k
	var fs := int(14 * k)
	var tw := _text_w(_f_body, text, fs)
	var box := Rect2(at + Vector2(-tw * 0.5 - 8.0 * k, -dy - 8.0 * k - fs - 6.0 * k), Vector2(tw + 16.0 * k, fs + 6.0 * k))
	box.position.x = clampf(box.position.x, 8.0, size.x - box.size.x - 8.0)
	var sb := UiKit.box(UiKit.PAPER, UiKit.LINE, 1, int(6 * k))
	c.draw_style_box(sb, box)
	c.draw_string(_f_body, box.position + Vector2(8.0 * k, 3.0 * k + _f_body.get_ascent(fs)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiKit.INK)


func _draw_route(c: Control) -> void:
	var hud: NavHud = NavExt.hud
	if hud == null or not is_instance_valid(hud) or not hud.tracking() or not MapPins.line_on:
		return
	var route: PackedVector2Array = hud.route
	if route.size() < 2:
		return
	var ah := NavGraph.ahead(route, hud.pos)
	if ah.size() >= 2 and ah[0].distance_to(hud.pos) > 0.5:
		ah.insert(0, hud.pos)
	if ah.size() < 2:
		return
	var k := _k
	var sp := PackedVector2Array()
	for q in ah:
		sp.append(w2s(q))
	# the last stretch from the road to the target is dotted when it leaves the road
	var n := sp.size()
	var dotted_from := n - 1
	var dest: Vector2 = hud.dest
	if n >= 3 and ah[n - 2].distance_to(dest) > 12.0 and ah[n - 1].distance_to(dest) < 0.5:
		var snap: Array = NavGraph.snap(dest) if not MapData.new_map() else []
		var on_road := not snap.is_empty() and (snap[0] as Vector2).distance_to(dest) < 6.0
		if MapData.new_map():
			on_road = MapPlan.road_dist(dest.x, dest.y) < 2.0
		if not on_road:
			dotted_from = n - 2
	var solid := sp.slice(0, dotted_from + 1)
	if solid.size() >= 2:
		c.draw_polyline(solid, UiKit.INK, 7.0 * k, true)
		c.draw_polyline(solid, UiKit.GOLD, 4.0 * k, true)
		for q in [solid[0], solid[solid.size() - 1]]:
			c.draw_circle(q, 3.5 * k, UiKit.INK)
			c.draw_circle(q, 2.0 * k, UiKit.GOLD)
	if dotted_from < n - 1:
		var a := sp[dotted_from]
		var b := sp[n - 1]
		var L := a.distance_to(b)
		var dd := 0.0
		while dd <= L:
			var q2 := a.lerp(b, dd / maxf(L, 0.001))
			c.draw_circle(q2, 3.5 * k, UiKit.INK)
			c.draw_circle(q2, 2.5 * k, UiKit.GOLD)
			dd += 10.0 * k
	# chevrons every 140 px showing the way
	var walked := 0.0
	var next := 70.0 * k
	for i in solid.size() - 1:
		var p0 := solid[i]
		var p1 := solid[i + 1]
		var seg := p0.distance_to(p1)
		while walked + seg >= next and seg > 0.01:
			var at := p0.lerp(p1, (next - walked) / seg)
			var d := (p1 - p0) / seg
			var nrm := Vector2(-d.y, d.x)
			var cs := 4.0 * k
			c.draw_polyline(PackedVector2Array([at - d * cs + nrm * cs, at + d * cs * 0.6, at - d * cs - nrm * cs]), Color(UiKit.INK, 0.6), 2.0 * k, true)
			next += 140.0 * k
		walked += seg


func _draw_compass_scale(c: Control) -> void:
	var k := _k
	var cp := Vector2(24.0 * k + 14.0 * k, size.y - 20.0 * k - 14.0 * k)
	c.draw_circle(cp, 14.0 * k, UiKit.CREAM)
	c.draw_arc(cp, 13.0 * k, 0.0, TAU, 32, UiKit.INK, 2.0 * k, true)
	var fs := int(18 * k)
	var nw := _text_w(_f_head, "N", fs)
	c.draw_string(_f_head, cp + Vector2(-nw * 0.5, fs * 0.33), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiKit.INK)
	# scale: the longest round length that fits in 140 px
	var best := 50.0
	for m: float in [50.0, 100.0, 250.0, 500.0, 1000.0, 2000.0]:
		if m / mpp <= 140.0 * k:
			best = m
	var L := best / mpp
	var x0 := cp.x + 28.0 * k
	var y := cp.y + 6.0 * k
	var col := UiKit.INK
	c.draw_line(Vector2(x0, y), Vector2(x0 + L, y), Color(UiKit.PAPER, 0.9), 6.0 * k)
	c.draw_line(Vector2(x0, y), Vector2(x0 + L, y), col, 2.0 * k)
	c.draw_line(Vector2(x0, y - 6.0 * k), Vector2(x0, y), col, 2.0 * k)
	c.draw_line(Vector2(x0 + L, y - 6.0 * k), Vector2(x0 + L, y), col, 2.0 * k)
	var lab := "%d m" % int(best) if best < 1000.0 else "%d km" % int(best / 1000.0)
	var lfs := int(14 * k)
	_halo_text(c, _f_bold, Vector2(x0 + (L - _text_w(_f_bold, lab, lfs)) * 0.5, y - 9.0 * k), lab, lfs, col, 3.0 * k)


# ================================================================================================ the card
func _open_card(m: Dictionary) -> void:
	_sel = m
	var swap := _card != null and is_instance_valid(_card)
	if swap:
		_card.queue_free()   # another pin: the content swaps, the card does not close and open again
	_card = MapCard.build(self, m)
	_ui.add_child(_card)
	_place_card()
	_card.minimum_size_changed.connect(_place_card)   # wrapped lines know their height a frame later
	if swap:
		_over.queue_redraw()
		return
	_card.modulate.a = 0.0
	var y := _card.position.y
	_card.position.y = y + 8.0 * _k
	var tw := _card.create_tween().set_parallel()
	tw.tween_property(_card, "modulate:a", 1.0, 0.12)
	tw.tween_property(_card, "position:y", y, 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_over.queue_redraw()


func _place_card() -> void:
	if _card == null or not is_instance_valid(_card):
		return
	_card.size = _card.get_combined_minimum_size()
	_card.position = Vector2(size.x - 24.0 * _k - _card.size.x, 76.0 * _k)


func close_card() -> void:
	if _card and is_instance_valid(_card):
		_card.queue_free()
	_card = null
	_sel = {}
	_over.queue_redraw()
	grab_focus()


func _refresh_card() -> void:
	if not _sel.is_empty():
		var m := _sel
		_open_card(m)
		_card.modulate.a = 1.0


func route_to(m: Dictionary) -> void:
	MapPins.line_on = true
	_track(m)


func track_only(m: Dictionary) -> void:
	MapPins.line_on = false
	_track(m)


func _track(m: Dictionary) -> void:
	var title := ""
	match String(m.type):
		"place":
			title = String(m.place.name)
		"story":
			title = String(m.title)
		"pin":
			title = MapPins.title(int(m.slot)) if bool(m.mine) else "%s's pin" % String(m.owner)
		"friend":
			title = String(m.name)
	NavExt.track(title, m.pos, String(m.track_id))
	if NavExt.hud:
		NavExt.hud.set("story_auto", String(m.type) == "story")
	_refresh_card()


func stop_route() -> void:
	NavExt.stop_guiding()
	if NavExt.hud:
		NavExt.hud.set("story_auto", false)
	_refresh_card()


func remove_pin(slot: int) -> void:
	if tracked_id() == MapPins.track_id(slot):
		NavExt.stop_guiding()
	MapPins.remove(slot)
	close_card()


## H: follow the story again (route + arrow to its current step).
func track_story() -> void:
	var s := _story()
	if s.is_empty():
		Events.toast.emit("No story step to follow right now")
		return
	route_to(s[0])
	_glide_to(s[0].pos, mpp)


# ================================================================================================ input
func _process(delta: float) -> void:
	var dirty := false
	if not _ease.is_empty():
		_ease.t = minf(1.0, float(_ease.t) + delta / float(_ease.dur))
		var e := 1.0 - pow(1.0 - float(_ease.t), 3.0)
		mpp = exp(lerpf(log(float(_ease.from_mpp)), log(float(_ease.to_mpp)), e))
		if _ease.has("anchor_w"):
			center = (_ease.anchor_w as Vector2) - ((_ease.anchor_s as Vector2) - size * 0.5) * mpp
		else:
			center = (_ease.from_c as Vector2).lerp(_ease.to_c, e)
		if float(_ease.t) >= 1.0:
			_ease = {}
		dirty = true
	if _glide.length() > 1.0 and not _press:
		_glide_t += delta
		center -= _glide * delta * mpp
		_glide *= exp(-6.0 * delta)
		if _glide_t > 0.5 or _glide.length() < 20.0:
			_glide = Vector2.ZERO
		dirty = true
	if _pad(delta):
		dirty = true
	if dirty:
		_clamp_center()
		_base_xf()
		_over.queue_redraw()
	_t_live -= delta
	if _t_live <= 0.0:
		_t_live = 0.25   # friends, you and the route: 4 times a second
		_over.queue_redraw()
		if MapPins.changed_n != _pins_seen:
			_pins_seen = MapPins.changed_n
			_layout()


## The valley never slides away: the view may go past an edge by a tenth of itself, and a view wider than the
## valley keeps it in the middle on that axis.
func _clamp_center() -> void:
	var b := MapData.bounds()
	var half := (size if size.x > 100.0 else Vector2(1600, 900)) * 0.5 * mpp
	var slack := half * 0.2
	var c := center
	for ax in 2:
		var lo: float = b.position[ax] + half[ax] - slack[ax]
		var hi: float = b.end[ax] - half[ax] + slack[ax]
		c[ax] = (lo + hi) * 0.5 if lo > hi else clampf(c[ax], lo, hi)
	center = c


func _zoom_at(factor: float, anchor: Vector2, dur := 0.12) -> void:
	var cur := mpp
	var to := clampf((float(_ease.to_mpp) if _ease.has("to_mpp") and _ease.has("anchor_w") else cur) / factor, MIN_MPP, _max_mpp())
	_ease = {"from_mpp": cur, "to_mpp": to, "anchor_w": s2w(anchor), "anchor_s": anchor, "t": 0.0, "dur": dur}


func _glide_to(w: Vector2, to_mpp: float, dur := 0.25) -> void:
	_glide = Vector2.ZERO
	_ease = {"from_mpp": mpp, "to_mpp": clampf(to_mpp, MIN_MPP, _max_mpp()), "from_c": center, "to_c": w, "t": 0.0, "dur": dur}


func _hit(at: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var bd := INF
	for h: Array in _hits:
		var d := (h[0] as Vector2).distance_to(at)
		if d <= float(h[1]) and d < bd:
			bd = d
			best = h[2]
	return best


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		_pad_off()
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(STEP, mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(1.0 / STEP, mb.position)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_close_lists()
				if mb.double_click:
					if _hit(mb.position).is_empty():
						_glide_to(s2w(mb.position), mpp / 2.0)
					return
				_press = true
				_dragging = false
				_press_at = mb.position
				_vel = Vector2.ZERO
				_glide = Vector2.ZERO
				grab_focus()
			else:
				if _press and not _dragging:
					_click(mb.position)
				elif _dragging:
					_glide = _vel
					_glide_t = 0.0
				_press = false
				_dragging = false
				mouse_default_cursor_shape = Control.CURSOR_ARROW
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_close_lists()
			_right_click(mb.position)
		accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _press:
			if not _dragging and mm.position.distance_to(_press_at) > 4.0:
				_dragging = true
				_ease = {}
				mouse_default_cursor_shape = Control.CURSOR_DRAG
			if _dragging:
				center -= mm.relative * mpp
				_vel = _vel.lerp(mm.velocity, 0.5)
				_clamp_center()
				_base_xf()
				_over.queue_redraw()
		else:
			var h := _hit(mm.position)
			if not _same(h, _hover) or h.is_empty() != _hover.is_empty():
				_hover = h
				_over.queue_redraw()
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not h.is_empty() else Control.CURSOR_ARROW
		accept_event()


func _click(at: Vector2) -> void:
	var h := _hit(at)
	if h.is_empty():
		close_card()
		return
	if String(h.type) == "cluster":
		_glide_to(h.pos, mpp / 2.0, 0.2)
		return
	_open_card(h)


func _right_click(at: Vector2) -> void:
	var h := _hit(at)
	if not h.is_empty() and String(h.type) == "pin" and bool(h.mine):
		remove_pin(int(h.slot))
		return
	var w := s2w(at)
	if not MapData.bounds().has_point(w):
		return
	var slot := MapPins.drop(w)
	MapPins.line_on = true
	NavExt.track(MapPins.title(slot), w, MapPins.track_id(slot))
	if NavExt.hud:
		NavExt.hud.set("story_auto", false)
	_open_card({"type": "pin", "slot": slot, "pos": w, "owner": Net.player_name(Net.my_id()), "mine": true,
		"track_id": MapPins.track_id(slot)})


func _close_lists() -> void:
	if _more_list and is_instance_valid(_more_list):
		_more_list.queue_free()
		_more_list = null
	if _search.has_focus():
		_search.release_focus()
	_results.visible = false


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed:
		var kc := (event as InputEventKey).keycode
		if _search.has_focus():
			if kc == KEY_ESCAPE:
				if _search.text != "":
					_search.text = ""
					_on_search("")
				else:
					_search.release_focus()
					_results.visible = false
					grab_focus()
				get_viewport().set_input_as_handled()
			elif kc == KEY_DOWN or kc == KEY_UP:
				if not _res.is_empty():
					_res_pick = clampi(_res_pick + (1 if kc == KEY_DOWN else -1), 0, _res.size() - 1)
					_results.queue_redraw()
				get_viewport().set_input_as_handled()
			elif kc == KEY_ENTER or kc == KEY_KP_ENTER:
				_pick_result(_res_pick)
				get_viewport().set_input_as_handled()
			return
		if event.is_echo():
			return
		var focus := get_viewport().gui_get_focus_owner()
		var in_card := focus != null and _card != null and is_instance_valid(_card) and _card.is_ancestor_of(focus)
		if kc == KEY_SLASH:
			_search.grab_focus()
			get_viewport().set_input_as_handled()
		elif kc == KEY_HOME:
			_glide_to(me(), mpp)
			get_viewport().set_input_as_handled()
		elif kc == KEY_H:
			track_story()
			get_viewport().set_input_as_handled()
		elif kc >= KEY_0 and kc <= KEY_9 and not in_card:
			var i := (kc - KEY_1) if kc != KEY_0 else 9
			if i >= 0 and i < MapData.CHIPS.size():
				_toggle_chip(MapData.CHIPS[i])
			get_viewport().set_input_as_handled()
		elif kc in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
			_zoom_at(STEP, size * 0.5)
			get_viewport().set_input_as_handled()
		elif kc in [KEY_MINUS, KEY_KP_SUBTRACT]:
			_zoom_at(1.0 / STEP, size * 0.5)
			get_viewport().set_input_as_handled()
		elif kc == KEY_ESCAPE and _card and is_instance_valid(_card) and not _sel.is_empty():
			close_card()
			get_viewport().set_input_as_handled()


# ================================================================================================ search
func _on_search(q: String) -> void:
	_search_chip.visible = q == ""
	q = q.strip_edges().to_lower()
	_res.clear()
	_res_pick = 0
	if q == "":
		_results.visible = false
		return
	var here := me()
	var scored: Array = []
	for p: Dictionary in MapData.places():
		var nm := String(p.name).to_lower()
		var kind := String(MapData.KIND_WORD.get(String(p.chip), "")).to_lower()
		var s := -1
		if nm.begins_with(q):
			s = 0
		elif (" " + nm).contains(" " + q):
			s = 1
		elif nm.contains(q):
			s = 2
		elif kind.begins_with(q) or String(p.area).to_lower().begins_with(q):
			s = 3
		if s >= 0:
			scored.append([s, here.distance_to(p.pos), p])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	for i in mini(8, scored.size()):
		_res.append(scored[i][2])
	_results.visible = true
	_results_layout()
	_results.queue_redraw()


func _results_layout() -> void:
	if _results == null:
		return
	var rows := maxi(1, _res.size())
	_results.size = Vector2(_search.size.x + 80.0 * _k, rows * 40.0 * _k)
	_results.position = Vector2(_search.position.x + _search.size.x - _results.size.x, _search.position.y + _search.size.y + 6.0 * _k)


func _draw_results(c: Control) -> void:
	var k := _k
	var sb := UiKit.box(UiKit.PAPER, UiKit.INK, 2, int(10 * k))
	sb.shadow_color = Color(UiKit.INK, 0.22)
	sb.shadow_size = int(10 * k)
	c.draw_style_box(sb, Rect2(Vector2.ZERO, c.size))
	var rh := 40.0 * k
	if _res.is_empty():
		var t := "No place called \"%s\"" % _search.text.strip_edges()
		c.draw_string(_f_body, Vector2(16.0 * k, rh * 0.5 + 6.0 * k), t, HORIZONTAL_ALIGNMENT_LEFT, c.size.x - 24.0 * k, int(16 * k), UiKit.INK2)
		return
	var here := me()
	for i in _res.size():
		var p: Dictionary = _res[i]
		var y := i * rh
		if i == _res_pick:
			c.draw_rect(Rect2(2, y + 2, c.size.x - 4, rh - 4), UiKit.PAPER2)
			c.draw_rect(Rect2(2, y + 2, 3.0 * k, rh - 4), UiKit.GOLD)
		if i > 0:
			c.draw_line(Vector2(10, y), Vector2(c.size.x - 10, y), UiKit.LINE, 1.0)
		var g := 20.0 * k
		UiGlyph.draw(c, String(p.glyph), Rect2(14.0 * k, y + (rh - g) * 0.5, g, g), UiKit.INK)
		var x := 14.0 * k + g + 10.0 * k
		var dist := MapData.dist_text(here.distance_to(p.pos))
		var dw := _text_w(_f_body, dist, int(14 * k))
		var nfs := int(16 * k)
		var nm := String(p.name)
		var room := c.size.x - x - dw - 28.0 * k
		c.draw_string(_f_body, Vector2(x, y + rh * 0.5 + nfs * 0.35), nm, HORIZONTAL_ALIGNMENT_LEFT, room, nfs, UiKit.INK)
		var used := minf(room, _text_w(_f_body, nm, nfs))
		if used + 60.0 * k < room:
			c.draw_string(_f_body, Vector2(x + used + 8.0 * k, y + rh * 0.5 + nfs * 0.35), String(p.area), HORIZONTAL_ALIGNMENT_LEFT, room - used - 8.0 * k, int(14 * k), UiKit.INK2)
		c.draw_string(_f_body, Vector2(c.size.x - 14.0 * k - dw, y + rh * 0.5 + nfs * 0.35), dist, HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * k), UiKit.INK2)


func _results_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var i := int((event as InputEventMouseMotion).position.y / (40.0 * _k))
		if i != _res_pick and i >= 0 and i < _res.size():
			_res_pick = i
			_results.queue_redraw()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_pick_result(int((event as InputEventMouseButton).position.y / (40.0 * _k)))
		_results.accept_event()


func _pick_result(i: int) -> void:
	if i < 0 or i >= _res.size():
		return
	var p: Dictionary = _res[i]
	_results.visible = false
	_search.release_focus()
	grab_focus()
	_glide_to(p.pos, minf(mpp, 1.2), 0.3)   # near: 1.2 m per pixel (spec 6.9)
	_open_card({"type": "place", "place": p, "pos": p.pos, "track_id": "map_" + String(p.id) if String(p.task) == "" else String(p.task)})


# ================================================================================================ gamepad
func _pad_off() -> void:
	if _pad_used:
		_pad_used = false
		_fill_hints()
		_layout()


## Left stick moves a cursor that pulls onto pins, right stick pans, LT / RT zoom (spec 6.8). True if it moved.
func _pad(delta: float) -> bool:
	if Input.get_connected_joypads().is_empty():
		return false
	var l := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	var r := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	var zt := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
	var moved := false
	if l.length() > 0.2 or r.length() > 0.2 or absf(zt) > 0.2:
		if not _pad_used:
			_pad_used = true
			_fill_hints()
			_layout()
		if _cursor == Vector2.INF:
			_cursor = size * 0.5
		moved = true
	if not _pad_used:
		return false
	if l.length() > 0.2:
		_cursor += l * l.length() * 700.0 * _k * delta
		var edge := size * 0.15
		var push := Vector2.ZERO
		if _cursor.x < edge.x:
			push.x = _cursor.x - edge.x
		elif _cursor.x > size.x - edge.x:
			push.x = _cursor.x - (size.x - edge.x)
		if _cursor.y < edge.y:
			push.y = _cursor.y - edge.y
		elif _cursor.y > size.y - edge.y:
			push.y = _cursor.y - (size.y - edge.y)
		center += push * 4.0 * delta * mpp
		_cursor = _cursor.clamp(edge * 0.5, size - edge * 0.5)
	else:
		var h := _hit(_cursor)
		if not h.is_empty() and h.has("s"):
			_cursor = _cursor.lerp(h.s, minf(1.0, delta * 12.0))
	if r.length() > 0.2:
		center += r * r.length() * 900.0 * _k * delta * mpp
	if absf(zt) > 0.2:
		_ease = {}
		var f := pow(1.25, zt * delta * 6.0)
		var aw := s2w(_cursor)
		mpp = clampf(mpp / f, MIN_MPP, _max_mpp())
		center = aw - (_cursor - size * 0.5) * mpp
	var h2 := _hit(_cursor)
	if not _same(h2, _hover) or h2.is_empty() != _hover.is_empty():
		_hover = h2
		moved = true
	return moved


func _unhandled_input(event: InputEvent) -> void:
	if not _pad_used and not (event is InputEventJoypadButton):
		return
	if event is InputEventJoypadButton and event.pressed:
		var bi := (event as InputEventJoypadButton).button_index
		var focus := get_viewport().gui_get_focus_owner()
		var in_card := focus != null and _card != null and is_instance_valid(_card) and _card.is_ancestor_of(focus)
		if _cursor == Vector2.INF:
			_cursor = size * 0.5
		if not _pad_used:
			_pad_used = true
			_fill_hints()
			_layout()
		match bi:
			JOY_BUTTON_A:
				if in_card:
					return
				var h := _hit(_cursor)
				if not h.is_empty():
					_click(_cursor)
					if _card and _card.has_meta("first"):
						(_card.get_meta("first") as Control).grab_focus()
				get_viewport().set_input_as_handled()
			JOY_BUTTON_X:
				_right_click(_cursor)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_Y:
				if not _sel.is_empty():
					if tracked_id() == String(_sel.get("track_id", "~")):
						stop_route()
					else:
						route_to(_sel)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_RIGHT_STICK:
				_glide_to(me(), mpp)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
				var cur := MapData.CHIPS.find(chips[0]) if chips.size() == 1 else 0
				cur = (cur + (1 if bi == JOY_BUTTON_RIGHT_SHOULDER else -1) + MapData.CHIPS.size()) % MapData.CHIPS.size()
				_toggle_chip_only(MapData.CHIPS[cur])
				get_viewport().set_input_as_handled()
			JOY_BUTTON_B:
				if in_card or not _sel.is_empty():
					close_card()
				else:
					var ui := get_tree().get_first_node_in_group("game_ui")
					if ui:
						ui.call("_close_panel")
				get_viewport().set_input_as_handled()


func _toggle_chip_only(id: String) -> void:
	chips = [id]
	if "map_chips" in Settings:
		Settings.set("map_chips", chips.duplicate())
	_layout()
	_drawn_mpp = -1.0
	_base_xf()
