class_name BuildMenu
extends RefCounted
## Build seat: the build menu (T). One ranch-journal card (the game's own paper card: dimmed world, Esc
## closes, mouse and gamepad focus) with four tabs - Structures, Pieces, Fences, Decor. Every entry shows
## what it costs in money, wood and stone and what it is good for. ONE accent colour: the journal's gold.

const PANEL := "build"
const TABS: Array[String] = ["Structures", "Pieces", "Fences", "Decor"]
const INK := Color("#3b2a20")
const PAPER2 := Color("#e9dabf")
const GOLD := Color("#d9962b")
const DIM := Color(0.23, 0.16, 0.12, 0.62)
const RED_INK := Color("#a23b2c")


static func open(tree: SceneTree, bm: BuildMode) -> void:
	var gui := tree.get_first_node_in_group("game_ui")
	if gui == null or not gui.has_method("_open"):
		return
	var v: VBoxContainer = gui._open(PANEL, Vector2(900, 0))
	v.add_theme_constant_override("separation", 10)
	v.add_child(gui._title("Build", 44))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	for i in TABS.size():
		tabs.add_child(gui._tab_button(TABS[i], i == bm.menu_tab, func() -> void:
			bm.menu_tab = i
			BuildMenu.open(tree, bm)))
	v.add_child(tabs)
	match bm.menu_tab:
		0:
			_structures(gui, v, bm)
		1:
			_pieces(gui, v, bm)
		2:
			_fences(gui, v, bm)
		_:
			_decor(gui, v, bm)
	v.add_child(_storage_line(gui))
	v.add_child(gui._button("Close (Esc)", Callable(gui, "_close_panel")))


static func _text(gui: Node, t: String, size: int, col: Color, wrap_w: float = 0.0) -> Label:
	var l: Label = gui._label(t, size, wrap_w > 0.0)
	l.add_theme_color_override("font_color", col)
	if wrap_w > 0.0:
		l.custom_minimum_size.x = wrap_w
	return l


static func _storage_line(gui: Node) -> Control:
	var wood := int(Game.inventory.get("wood", 0))
	var stone := int(Game.inventory.get("stone", 0))
	return _text(gui, "Ranch storage:  %d wood  ·  %d stone  ·  %s        Wood and stone: Nailed It Hardware in town." % [wood, stone, Defs.money(Game.wallet)], 16, DIM)


## A paper tile you can click: title, a cost line and a small note. The gold edge shows on hover / focus.
static func _tile(gui: Node, title: String, cost: String, note: String, afford: bool, w: float, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(w, 0)
	b.pressed.connect(cb)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = PAPER2 if st != "pressed" else PAPER2.darkened(0.06)
		sb.border_color = GOLD if st != "normal" else Color(INK, 0.22)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		if st == "focus":
			sb.bg_color = Color(0, 0, 0, 0)
		b.add_theme_stylebox_override(st, sb)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 1)
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 12
	box.offset_right = -12
	box.offset_top = 7
	box.offset_bottom = -7
	var t := _text(gui, title, 19, INK)
	if gui.get("font_bold") is Font:
		t.add_theme_font_override("font", gui.get("font_bold"))
	box.add_child(t)
	box.add_child(_text(gui, cost, 15, INK if afford else RED_INK))
	if note != "":
		var n := _text(gui, note, 14, DIM, w - 26.0)
		box.add_child(n)
	b.add_child(box)
	# the button is as tall as its text
	var fit := func() -> void:
		if is_instance_valid(b) and is_instance_valid(box):
			b.custom_minimum_size.y = box.get_combined_minimum_size().y + 16.0
	box.minimum_size_changed.connect(fit)
	fit.call_deferred()
	for c in box.get_children():
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


static func _grid(cols: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	return g


static func _structures(gui: Node, v: VBoxContainer, bm: BuildMode) -> void:
	v.add_child(_text(gui, "Mark out a site, bring wood and stone, then hammer it up together - more friends, faster.", 16, DIM, 860.0))
	var g := _grid(2)
	for id: String in BuildDefs.STRUCT_ORDER:
		var d: Dictionary = BuildDefs.STRUCTS[id]
		var have := BuildExt.count_done(id)
		var title := String(d.name) + ("   (built)" if have > 0 else "")
		var cost := "%s to mark out  ·  then %s" % [Defs.money(int(d.plan)), BuildExt._need_text(int(d.wood), int(d.stone))]
		g.add_child(_tile(gui, title, cost, String(d.does), Game.wallet >= int(d.plan), 436.0, func() -> void: bm.pick("struct", id)))
	v.add_child(g)


static func _pieces(gui: Node, v: VBoxContainer, bm: BuildMode) -> void:
	v.add_child(_text(gui, "Snap pieces together on the ranch: floor first, walls on its edges, a roof on top. Up to three storeys.", 16, DIM, 860.0))
	# look and paint
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(_text(gui, "Made of", 16, INK))
	for i in BuildDefs.LOOKS.size():
		row.add_child(gui._tab_button(BuildDefs.LOOKS[i], i == bm.look, func() -> void:
			bm.look = i
			BuildMenu.open(gui.get_tree(), bm)))
	var gap := Control.new()
	gap.custom_minimum_size.x = 18
	row.add_child(gap)
	row.add_child(_text(gui, "Paint", 16, INK))
	for i in BuildDefs.PAINTS.size():
		row.add_child(_swatch(gui, i, i == bm.paint, bm))
	v.add_child(row)
	var g := _grid(3)
	for t: int in BuildDefs.PIECE_ORDER:
		var d: Dictionary = BuildDefs.PIECES[t]
		var c := BuildDefs.cost(t, bm.look)
		g.add_child(_tile(gui, String(d.name), BuildDefs.cost_text(c), String(d.tip), BuildExt.afford(t, bm.look) == "", 288.0, func() -> void: bm.pick("piece", t)))
	v.add_child(g)
	v.add_child(_text(gui, "Taking a piece down (right click) gives all its wood and stone back. Middle click repaints a piece with the chosen paint.", 14, DIM, 860.0))


static func _swatch(gui: Node, i: int, on: bool, bm: BuildMode) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(30, 30)
	b.tooltip_text = String(BuildDefs.PAINTS[i][0])
	var col: Color = BuildDefs.PAINTS[i][1] if i > 0 else BuildMeshes.NATURAL[bm.look]
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.border_color = GOLD if (on or st == "hover") else Color(INK, 0.35)
		sb.set_border_width_all(3 if on else 2)
		sb.set_corner_radius_all(15)
		if st == "focus":
			sb.bg_color = Color(0, 0, 0, 0)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(func() -> void:
		bm.paint = i
		BuildMenu.open(gui.get_tree(), bm))
	return b


static func _fences(gui: Node, v: VBoxContainer, bm: BuildMode) -> void:
	v.add_child(_text(gui, "Draw a fence line: click where it starts, click where it ends. Posts and rails join up by themselves.", 16, DIM, 860.0))
	var g := _grid(2)
	for t: int in BuildDefs.FENCE_ORDER:
		var d: Dictionary = BuildDefs.PIECES[t]
		var c := BuildDefs.cost(t, 0)
		var per := "  each" if t == BuildDefs.FENCE else ""
		g.add_child(_tile(gui, String(d.name), BuildDefs.cost_text(c) + per, String(d.tip), BuildExt.afford(t, 0) == "", 436.0, func() -> void: bm.pick("fence", t)))
	v.add_child(g)


static func _decor(gui: Node, v: VBoxContainer, bm: BuildMode) -> void:
	v.add_child(_text(gui, "Lights, trees and other decorations. A kit from Nailed It Hardware is used before money.", 16, DIM, 860.0))
	var g := _grid(3)
	for i in Defs.BUILD_ORDER.size():
		var t: String = Defs.BUILD_ORDER[i]
		var d: Dictionary = Defs.BUILDS[t]
		var kits := int(Game.inventory.get("kit_" + t, 0))
		var cost := ("kit x%d in storage - free" % kits) if kits > 0 else Defs.money(int(d.cost))
		var note := "Counts for the Light It Up job." if d.get("light", false) else ""
		g.add_child(_tile(gui, String(d.name), cost, note, BuildMode.can_afford(t), 288.0, func() -> void: bm.pick("decor", i)))
	v.add_child(g)
