class_name GameUI
extends CanvasLayer

const BizSkin := preload("res://scripts/ui_skins.gd")
## All UI in one layer: main menu, HUD, shops, character creator, settings, pause, toasts.
## "Ranch journal" style (indie 3D look, playtester feedback round 3): warm cream paper cards with
## a brown ink outline, a pine-green tag on each card's corner, dashed dividers, chunky pill buttons
## with a little depth. Pine green = main action, berry red = leave/quit, gold = money/highlights.
## The main menu itself is a 3D signpost in the world (MenuDiorama).

const INK := Color("#3b2a20")        # brown ink: outlines + text on paper
const PAPER := Color("#f6ecda")      # card paper
const PAPER2 := Color("#e9dabf")     # buttons, inputs, tiles
const PINE := Color("#3e7a55")
const GOLD := Color("#d9962b")
const TEXT := INK
const DIM := Color("#8a7360")
const ACCENT := PINE
const CREAM := Color("#fff7e8")
const DANGER := Color("#c4513a")
const GOOD := Color("#2f7a4f")
const RED := DANGER
const PAPER_LINE := Color(0.23, 0.16, 0.12, 0.9)
const CANDY := {"green": PINE, "red": DANGER}

var font_body: Font
var font_hand: Font
var font_xmas: Font
var font_bold: Font
var theme_main: Theme
var juice: UIJuice
var menu_panel: Control
var menu_rows: VBoxContainer
var host_box: PanelContainer
var join_box: PanelContainer
var menu_items: Dictionary = {}
var font_spaced: Font
var radio_pill: Label
var wanted_stars: WantedStars
var hand_slot: Control = null   # --- ui2 seat --- the held thing at the bottom middle (replaces the strip)
var backpack_bar: PanelContainer   # the backpack strip above the prompt: one numbered pocket per thing
var _bar_row: HBoxContainer
var _inv_tab := "all"
var _inv_scroll: ScrollContainer
var _inv_pending := false
var radio_edit: LineEdit
var _candy_cache: Dictionary = {}

var menu: Control
var hud: Control
var panel_root: Control
var loading: Control
var toast_box: VBoxContainer
var big_msg: Label
var big_sub: Label
var big_box: Control
var prompt_label: Label
var money_label: Label
var clock_label: Label
var rank_label: Label
var mission_label: Label
var hunger_bar: ProgressBar
var energy_bar: ProgressBar
var seed_label: Label
var carry_label: Label
var car_box: Control
var speed_label: Label
var fuel_bar: ProgressBar
var compass: Control
var players_box: Label
var error_label: Label
var status_label: Label
var name_edit: LineEdit
var ip_edit: LineEdit
var code_edit: LineEdit
var lobby_list: VBoxContainer
var new_ranch_check: CheckBox
var sandbox_check: CheckBox
var _times_re: RegEx       # " x5" / "3 x " written with a letter x
var _big_t := 0.0
var _big_age := 1.0          # seconds the banner has been up (drives its short fade-in)
var _prompt_tw: Tween
var race_label: Label
var build_label: Label
var tut_label: Label
var tut_box: VBoxContainer   # "Getting started" on top of the jobs card (new players only)
var tut_tag: Label
var tut_bar: ProgressBar
var tut_more: Label
var jobs_tag: Control
var _tut_step := -1          # step on screen right now (-1 = not drawn yet)
var _was_inside := false     # the local player stood in a walk-in store last time we looked
var chat_edit: LineEdit
var mic_label: Label
var _last_lobbies: Array = []
var in_game := false
var open_panel := ""
var diorama: MenuDiorama
var menu_side: Control
var prompt_box: PanelContainer
var prompt_row: HBoxContainer
var _prompt_text := ""
var _prompt_want := ""  # what the game asks for; nothing is shown while a card is open
var big_title_color := PINE
var loading_tip: Label
var loading_cancel: Button
var build_rich: RichTextLabel
var mission_rich: RichTextLabel
var storage_label: Label
var loan_label: Label
var _kb_nav := false   # last input came from keyboard / controller (show focus rings)
var _compass_pool: Array[Label] = []
var _key_re: RegEx
var _split_re: RegEx
var players_title: Label
var players_panel: Control
var build_panel: Control
var needs_card: Control
var fade_root: Control       # closing cards finish their short fade here, out of reach of mouse and keys
var money_delta: Label       # "+$340" next to the wallet for a moment
var _money_shown := -1.0     # cents on screen right now (-1 = nothing shown yet)
var _money_goal := 0
var _money_tw: Tween
var _money_quiet_ms := 0     # until then the wallet is set without counting (joining, loading)
var _delta_sum := 0
var _delta_tw: Tween
var card_pc: PanelContainer   # the card _open() built last (business skins dress it)
var keys_hint: Label         # "J tasks · I inventory · F1 help" under the clock line, first minutes only
var _hint_left := 0.0        # seconds the key hint stays up


func _ready() -> void:
	layer = 10
	add_to_group("game_ui")
	_load_fonts()
	_build_theme()
	if not InputMap.has_action("inventory"):
		Settings._add_key("inventory", [KEY_I])
	juice = UIJuice.new()
	add_child(juice)
	var wk := WheelKeys.new()   # --- ui2 seat --- Q: the radial wheel (tap: the last thing you held)
	wk.name = "WheelKeys"
	wk.ui = self
	add_child(wk)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme_main
	add_child(root)
	juice.watch(root)
	_build_hud(root)
	panel_root = Control.new()
	panel_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel_root)
	fade_root = Control.new()
	fade_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade_root)
	_build_menu(root)
	root.move_child(fade_root, -1)
	root.move_child(panel_root, -1)  # cards (help, creator, settings...) draw above the menu diorama
	_build_loading(root)
	_build_toasts(root)
	Events.toast.connect(toast)
	Events.big_message.connect(big_message)
	Events.interact_prompt.connect(func(t: String) -> void:
		_prompt_want = t
		_set_prompt("" if open_panel != "" else t))
	Events.wallet_changed.connect(func(_c: int) -> void: _refresh_hud())
	Events.xp_changed.connect(func(_x: int, _r: int) -> void: _refresh_hud())
	Events.missions_changed.connect(_refresh_hud)
	Events.needs_changed.connect(func(h: float, e: float) -> void: hunger_bar.value = h; energy_bar.value = e)
	Events.open_shop.connect(open_shop)
	Events.open_creator.connect(open_creator)   # the mirror in Cozy Threads asks for the outfit picker this way
	Events.carry_changed.connect(func(item: String) -> void:
		var hint := "X: drop it"
		if item.begins_with("goods:"):
			hint = "To a vehicle or the ranch storage (E) · X: drop"
		elif item.begins_with("food:"):
			hint = "Left mouse: take a bite · X: drop"
		elif item.begins_with("item:"):   # --- items seat ---
			hint = ItemsCarry.hint(item)
		elif item.begins_with("help:"):
			hint = "X: let go"
		if Defs.stashable(item) and Game.backpack_cap(Net.my_id()) > 0:
			hint += " · Z: backpack"
		carry_label.text = ("Holding: %s\n%s" % [_nice(Defs.carry_name(item)), hint]) if item != "" else ""
		carry_label.visible = item != ""
		_inv_changed())
	Events.inventory_changed.connect(_inv_changed)
	Steamworks.lobby_list_received.connect(_on_lobbies)
	Events.players_changed.connect(_refresh_players)
	Events.radio_changed.connect(_on_radio_changed)


func _load_fonts() -> void:
	font_body = _font("res://assets/fonts/nunito/Nunito-Medium-Static.ttf")
	if font_body == null:
		font_body = _font("res://assets/fonts/fredoka/Fredoka-Variable.ttf")
	font_hand = _font("res://assets/fonts/patrickhand/PatrickHand-Regular.ttf")
	font_xmas = _font("res://assets/fonts/mountainsofchristmas/MountainsofChristmas-Bold.ttf")
	if font_xmas == null:
		font_xmas = font_hand
	font_bold = _font("res://assets/fonts/nunito/Nunito-ExtraBold-Static.ttf")
	if font_bold == null:
		font_bold = _font("res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf")
	if font_bold == null and font_body:
		var fv := FontVariation.new()
		fv.base_font = font_body
		fv.variation_opentype = {"wght": 640}
		font_bold = fv
	if font_bold == null:
		font_bold = font_hand
	var fs := FontVariation.new()
	fs.base_font = font_bold
	fs.spacing_glyph = 3
	font_spaced = fs


func _font(p: String) -> Font:
	if ResourceLoader.exists(p):
		return load(p)
	return null


func _paper_style(border: Color = PAPER_LINE) -> StyleBoxFlat:
	if menu_new and border == PAPER_LINE:   # --- art seat --- every card is the kit's panel
		return UiKit.panel_box()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(14)
	sb.corner_detail = 8
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 16
	sb.content_margin_bottom = 20
	sb.shadow_color = Color(0.16, 0.09, 0.04, 0.32)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 6)
	return sb


func _flat_box(bg: Color, radius: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = INK
	sb.set_border_width_all(2)
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 6
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 7
	sb.content_margin_bottom = 6
	return sb


## Button looks: "" = paper pill (turns pine on hover), "primary" = pine, "danger" = berry.
func _btn_styles(kind: String) -> Dictionary:
	if _candy_cache.has(kind):
		return _candy_cache[kind]
	if menu_new:   # --- art seat --- the kit's buttons: paper (secondary), gold (the one primary), no pine, no berry
		var kb := UiKit.button("", Callable(), "primary" if kind == "primary" else "secondary")
		var kst := {}
		for sname in ["normal", "hover", "pressed", "focus", "disabled"]:
			var sbk := (kb.get_theme_stylebox(sname) as StyleBoxFlat).duplicate() as StyleBoxFlat
			if sname != "focus":
				sbk.content_margin_top = UiKit.px(8)
				sbk.content_margin_bottom = UiKit.px(8)
			if kind == "picked" and sname in ["normal", "hover", "pressed"]:
				sbk.bg_color = UiKit.INK if sname != "hover" else UiKit.INK.lightened(0.15)
				sbk.border_color = UiKit.INK
			kst[sname] = sbk
		kst["hover_pressed"] = kst["pressed"]
		kb.free()
		_candy_cache[kind] = kst
		return kst
	var base := PAPER2
	var hov := PINE
	if kind == "primary":
		base = PINE
		hov = PINE.lightened(0.12)
	elif kind == "danger":
		base = DANGER
		hov = DANGER.lightened(0.12)
	var n := _flat_box(base)
	var h := _flat_box(hov)
	var p := _flat_box(hov.darkened(0.15))
	p.border_width_bottom = 2
	p.content_margin_top = 9
	p.content_margin_bottom = 6
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.border_color = Color(GOLD, 0.95)
	f.set_border_width_all(2)
	f.set_corner_radius_all(12)
	f.set_expand_margin_all(3)
	var d := _flat_box(Color(PAPER2, 0.5))
	d.border_color = Color(INK, 0.35)
	var st := {"normal": n, "hover": h, "pressed": p, "hover_pressed": p, "focus": f, "disabled": d}
	_candy_cache[kind] = st
	return st


func _build_theme() -> void:
	theme_main = Theme.new()
	if font_body:
		theme_main.default_font = font_body
	theme_main.default_font_size = UiKit.px(19) if menu_new else 19   # --- art seat --- sizes follow the window
	theme_main.set_color("font_color", "Label", TEXT)
	theme_main.set_stylebox("panel", "PanelContainer", _paper_style())
	var st := _btn_styles("")
	for k in st:
		theme_main.set_stylebox(k, "Button", st[k])
	if font_bold:
		theme_main.set_font("font", "Button", font_bold)
	theme_main.set_font_size("font_size", "Button", UiKit.px(19) if menu_new else 19)
	theme_main.set_color("font_color", "Button", INK)
	theme_main.set_color("font_focus_color", "Button", INK)
	for k in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		theme_main.set_color(k, "Button", INK if menu_new else CREAM)   # --- art seat --- kit hover keeps ink
	theme_main.set_color("font_disabled_color", "Button", Color(INK, 0.4))
	for k in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		theme_main.set_color(k, "CheckBox", INK)
	var cbn := StyleBoxEmpty.new()
	for k in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		theme_main.set_stylebox(k, "CheckBox", cbn)
	theme_main.set_icon("unchecked", "CheckBox", _tick_box(false))
	theme_main.set_icon("checked", "CheckBox", _tick_box(true))
	theme_main.set_constant("h_separation", "CheckBox", 10)
	var le := _flat_box(CREAM, 8)
	le.border_width_bottom = 2
	theme_main.set_stylebox("normal", "LineEdit", le)
	theme_main.set_stylebox("focus", "LineEdit", st.focus)
	theme_main.set_color("font_color", "LineEdit", INK)
	theme_main.set_color("font_placeholder_color", "LineEdit", Color(INK, 0.4))
	theme_main.set_color("caret_color", "LineEdit", INK if menu_new else PINE)
	theme_main.set_color("selection_color", "LineEdit", Color(GOLD, 0.4))
	var track := StyleBoxFlat.new()
	track.bg_color = PAPER2
	track.border_color = INK
	track.set_border_width_all(2)
	track.set_corner_radius_all(6)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	theme_main.set_stylebox("slider", "HSlider", track)
	var area := track.duplicate() as StyleBoxFlat
	area.bg_color = INK if menu_new else PINE   # --- art seat --- bars fill with ink
	theme_main.set_stylebox("grabber_area", "HSlider", area)
	theme_main.set_stylebox("grabber_area_highlight", "HSlider", area)
	theme_main.set_icon("grabber", "HSlider", UIJuice.blob_texture(24, GOLD, INK, 0, false))
	theme_main.set_icon("grabber_highlight", "HSlider", UIJuice.blob_texture(26, GOLD.lightened(0.2), INK, 0, false))
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = PAPER2
	bar_bg.border_color = INK
	bar_bg.set_border_width_all(2)
	bar_bg.set_corner_radius_all(6)
	theme_main.set_stylebox("background", "ProgressBar", bar_bg)
	# thin ink scrollbars for long cards (dealer list, credits, help)
	var sc_track := StyleBoxFlat.new()
	sc_track.bg_color = Color(INK, 0.08)
	sc_track.set_corner_radius_all(5)
	sc_track.content_margin_left = 5
	sc_track.content_margin_right = 5
	var sc_grab := StyleBoxFlat.new()
	sc_grab.bg_color = Color(INK, 0.4)
	sc_grab.set_corner_radius_all(5)
	sc_grab.content_margin_left = 5
	sc_grab.content_margin_right = 5
	var sc_hot := sc_grab.duplicate() as StyleBoxFlat
	sc_hot.bg_color = Color(INK, 0.6)
	theme_main.set_stylebox("scroll", "VScrollBar", sc_track)
	theme_main.set_stylebox("scroll_focus", "VScrollBar", sc_track)
	theme_main.set_stylebox("grabber", "VScrollBar", sc_grab)
	theme_main.set_stylebox("grabber_highlight", "VScrollBar", sc_hot)
	theme_main.set_stylebox("grabber_pressed", "VScrollBar", sc_hot)
	theme_main.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	theme_main.set_stylebox("focus", "ScrollContainer", StyleBoxEmpty.new())
	theme_main.set_color("default_color", "RichTextLabel", INK)
	if font_body:
		theme_main.set_font("normal_font", "RichTextLabel", font_body)
	if font_bold:
		theme_main.set_font("bold_font", "RichTextLabel", font_bold)
	theme_main.set_font_size("normal_font_size", "RichTextLabel", UiKit.px(17) if menu_new else 17)
	theme_main.set_font_size("bold_font_size", "RichTextLabel", UiKit.px(17) if menu_new else 17)
	theme_main.set_constant("line_separation", "RichTextLabel", 3)


## Gives a button the pine (primary) or berry (danger) look; anything else stays a paper pill.
func _candy(b: Button, color_name: String, auto := false) -> Button:
	var kind := "primary" if color_name == "green" else ("danger" if color_name == "red" else "")
	if kind == "":
		return b
	if menu_new and kind == "primary" and not auto:   # --- art seat --- a picked choice is ink; gold stays for the one go-button
		kind = "picked"
	var st := _btn_styles(kind)
	for k in st:
		b.add_theme_stylebox_override(k, st[k])
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, (UiKit.WARN.darkened(0.1) if kind == "danger" else (UiKit.PAPER if kind == "picked" else INK)) if menu_new else CREAM)
	return b


## Square tick box for check boxes (round ones read as "pick one of these" radio buttons).
func _tick_box(on: bool) -> ImageTexture:
	var n := 26
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var fill := (INK if menu_new else PINE) if on else CREAM
	var a := Vector2(6.8, 13.6)
	var b := Vector2(11.2, 18.0)
	var c := Vector2(19.4, 8.4)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var q := (p - Vector2(n, n) * 0.5).abs() - Vector2(6.0, 6.0)
			var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - 6.0
			var col := fill.lerp(INK, clampf(d + 2.5, 0.0, 1.0))
			if on:
				var dt := minf(p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)), p.distance_to(Geometry2D.get_closest_point_to_segment(p, b, c)))
				col = col.lerp(CREAM, clampf(2.0 - dt, 0.0, 1.0))
			col.a = clampf(0.5 - d, 0.0, 1.0)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


## Text from anywhere in the game, tidied for display: " - " used as a dash becomes a real dash.
func _nice(text: String) -> String:
	if text.contains(" x"):
		if _times_re == null:
			_times_re = RegEx.create_from_string("(?<=[^ ]) x(?=\\d)|(?<=\\d) x(?= [^ ])")
		text = _times_re.sub(text, " ×", true)
	return text.replace(" - ", " — ") if text.contains(" - ") else text


## Leave / quit look berry red, the main "go" actions pine green, everything else paper.
func _auto_color(text: String) -> String:
	var t := text.to_lower().strip_edges()
	for w in ["quit", "leave"]:
		if t.begins_with(w):
			return "red"
	for w in ["host with steam", "resume", "done", "let's go", "find friends"]:
		if t.begins_with(w):
			return "green"
	return ""


## Card title: a pine-green tag stuck on the card, slightly crooked, plus a dashed rule under it.
func _title(text: String, size: int = 44, center: bool = false) -> Control:
	if menu_new:   # --- art seat --- the kit's title: Patrick Hand and the short gold rule
		var kt := UiKit.title(_nice(text))
		if center:
			kt.alignment = BoxContainer.ALIGNMENT_CENTER
			for c in kt.get_children():
				(c as Control).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		return kt
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if center else Control.SIZE_SHRINK_BEGIN
	var l := Label.new()
	l.text = text
	if font_bold:
		l.add_theme_font_override("font", font_bold)
	l.add_theme_font_size_override("font_size", clampi(int(size * 0.6), 18, 40))
	l.add_theme_color_override("font_color", CREAM)
	var sb := StyleBoxFlat.new()
	sb.bg_color = PINE
	sb.border_color = INK
	sb.set_border_width_all(2)
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 2
	sb.content_margin_bottom = 3
	l.add_theme_stylebox_override("normal", sb)
	holder.add_child(l)
	l.rotation_degrees = -1.5
	var fit := func() -> void:
		var ms := l.get_combined_minimum_size()
		l.size = ms
		l.position = Vector2(2, 4)
		holder.custom_minimum_size = ms + Vector2(6, 8)
	holder.ready.connect(fit)
	l.minimum_size_changed.connect(fit)
	box.add_child(holder)
	box.add_child(_dashes())
	return box


## A dashed ink rule with a little diamond in the middle (journal divider).
func _dashes() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 10)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var y := c.size.y * 0.5
		var x := 0.0
		while x < c.size.x:
			c.draw_line(Vector2(x, y), Vector2(minf(x + 7.0, c.size.x), y), Color(INK, 0.35), 2.0)
			x += 13.0
		var m := Vector2(c.size.x * 0.5, y)
		c.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -5), m + Vector2(5, 0), m + Vector2(0, 5), m + Vector2(-5, 0)]), Color(GOLD, 0.9)))
	c.resized.connect(c.queue_redraw)
	return c


## Small section label in spaced capitals ("HOST A GAME").
func _sticker(text: String, _color_name: String = "", _deg: float = 0.0, size: int = 22) -> Control:
	if menu_new:   # --- art seat --- the kit's section heading
		return UiKit.label(_nice(text), maxi(UiKit.T_SMALL, int(size * 1.05)) if size < 22 else UiKit.T_SECTION, INK, "head")
	var l := Label.new()
	l.text = _nice(text).to_upper()
	if font_spaced:
		l.add_theme_font_override("font", font_spaced)
	l.add_theme_font_size_override("font_size", maxi(13, int(size * 0.62)))
	l.add_theme_color_override("font_color", PINE)
	return l


func _header(text: String, size: int = 34, xmas: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	if font_bold:
		l.add_theme_font_override("font", font_bold)
	l.add_theme_font_size_override("font_size", int(size * 0.85))
	l.add_theme_color_override("font_color", PINE if (xmas and not menu_new) else TEXT)
	return l


func _label(text: String, size: int = 20, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = _nice(text)
	l.add_theme_font_size_override("font_size", size)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = _nice(text)
	b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_ALL
	_candy(b, _auto_color(text), true)
	return b


const HUD_DARK := Color(0.11, 0.08, 0.06)


## Play-screen text: cream with a dark outline, so it reads on snow by day and at night without a box.
func _hud_ink(l: Control, outline: int = 6) -> void:
	if font_bold:
		l.add_theme_font_override("font", font_bold)  # thin letters drown in their outline on snow
	l.add_theme_color_override("font_color", CREAM)
	l.add_theme_color_override("font_outline_color", Color(HUD_DARK, 0.92))
	l.add_theme_constant_override("outline_size", outline)


## A thin dark see-through backing for the few play-screen bits that need one (prompt, notes).
func _hud_back(radius: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(HUD_DARK, 0.55)
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 6
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 5
	return sb


## A corner holder for play-screen bits: placed like a card, but with no paper behind it.
func _hud_corner(anchor: int) -> PanelContainer:
	var pc := _panel(hud, anchor, Vector2.ZERO)
	pc.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pc


func _panel(parent: Control, anchor: int, min_size: Vector2) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.custom_minimum_size = min_size
	parent.add_child(pc)
	pc.set_anchors_and_offsets_preset(anchor, Control.PRESET_MODE_MINSIZE, 16)
	if anchor in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_CENTER_RIGHT]:
		pc.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	if anchor in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_CENTER_BOTTOM]:
		pc.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return pc


# ======================================================================== main menu
func _build_menu(root: Control) -> void:
	if title_new:   # --- art seat --- scripts/ui/screens/title_menu.gd builds the same members
		TitleMenu.build(self, root)
		_menu_show("")
		return
	menu = Control.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(menu)
	var bg := ColorRect.new()
	bg.color = Color("#2a2420")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(bg)
	if DisplayServer.get_name() != "headless":
		diorama = MenuDiorama.new()
		diorama.set_anchors_preset(Control.PRESET_FULL_RECT)
		menu.add_child(diorama)
		diorama.plank_pressed.connect(_on_plank)
	# right column: the rancher's name note on top, the Host / Join card under it
	# (one column, so a long list of friends' games can never run into the name note)
	var side := VBoxContainer.new()
	side.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	side.offset_right = -44
	side.offset_top = 34
	side.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	side.add_theme_constant_override("separation", 16)
	menu.add_child(side)
	menu_side = side
	var nc := PanelContainer.new()
	nc.custom_minimum_size.x = 520
	side.add_child(nc)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	nc.add_child(col)
	menu_rows = col
	menu_panel = nc
	var nh := HBoxContainer.new()
	nh.add_theme_constant_override("separation", 12)
	col.add_child(nh)
	var nl := _label("Your name", 18)
	nl.add_theme_color_override("font_color", DIM)
	nh.add_child(nl)
	name_edit = LineEdit.new()
	name_edit.text = Settings.player_name
	name_edit.max_length = 20
	name_edit.placeholder_text = "type a name"
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_changed.connect(func(t: String) -> void: Settings.player_name = t.strip_edges().substr(0, 20); Settings.save_settings())
	name_edit.text_submitted.connect(func(_t: String) -> void: name_edit.release_focus())
	nh.add_child(name_edit)
	var credits_b := _button("Credits", func() -> void: _menu_show(""); open_credits())
	nh.add_child(credits_b)
	status_label = _label(_plain_status(Steamworks.init_message), 16, true)
	status_label.add_theme_color_override("font_color", DIM)
	col.add_child(status_label)
	error_label = _label("", 17, true)
	error_label.add_theme_color_override("font_color", DANGER)
	error_label.visible = false
	col.add_child(error_label)
	if diorama == null:
		# no 3D (headless tests): plain list of the same choices
		for it in MenuDiorama.PLANKS:
			var pid: String = it[0]
			col.add_child(_button(String(it[1]), func() -> void: _on_plank(pid)))
	host_box = PanelContainer.new()
	host_box.custom_minimum_size.x = 520
	side.add_child(host_box)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 12)
	host_box.add_child(hv)
	hv.add_child(_title("Host a game", 40))
	var hl := _label("Your friends join your ranch. It is saved on your PC.", 17, true)
	hl.add_theme_color_override("font_color", DIM)
	hv.add_child(hl)
	var hb := _button("Host with Steam friends", func() -> void: _host(true))
	hb.add_theme_font_size_override("font_size", 22)
	hv.add_child(hb)
	hv.add_child(_button("Host without Steam (same Wi-Fi or IP address)", func() -> void: _host(false)))
	new_ranch_check = CheckBox.new()
	new_ranch_check.text = "Start a brand-new ranch (replaces your saved one)"
	hv.add_child(new_ranch_check)
	# --- full version, step 0 --- a ranch saved by the first playtest is not loaded (it is kept on disk): say why
	var old_note := Game.old_save_text(false)
	if old_note != "":
		new_ranch_check.text = "Start a brand-new ranch"
		new_ranch_check.button_pressed = true
		var old_label := _label(old_note, 15, true)
		old_label.add_theme_color_override("font_color", DIM)
		old_label.custom_minimum_size.x = 480
		hv.add_child(old_label)
	sandbox_check = CheckBox.new()
	sandbox_check.text = "Sandbox: lots of money, no loan"
	hv.add_child(sandbox_check)
	join_box = PanelContainer.new()
	join_box.custom_minimum_size.x = 520
	side.add_child(join_box)
	var jv := VBoxContainer.new()
	jv.add_theme_constant_override("separation", 12)
	join_box.add_child(jv)
	jv.add_child(_title("Join a friend", 40))
	jv.add_child(_button("Find friends' games", func() -> void:
		status_label.text = "Looking for games..."
		Steamworks.request_lobby_list()))
	lobby_list = VBoxContainer.new()
	lobby_list.add_theme_constant_override("separation", 6)
	jv.add_child(lobby_list)
	var ch := _label("Got a code? Your friend sees it in their pause menu (Esc).", 16, true)
	ch.add_theme_color_override("font_color", DIM)
	jv.add_child(ch)
	var jh := HBoxContainer.new()
	jh.add_theme_constant_override("separation", 8)
	jv.add_child(jh)
	code_edit = LineEdit.new()
	code_edit.placeholder_text = "6-letter code"
	code_edit.max_length = 12
	code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_edit.text_submitted.connect(func(_t: String) -> void: _join_code())
	jh.add_child(code_edit)
	jh.add_child(_button("Join code", _join_code))
	var ipl := _label("No Steam? Type the host's IP address (in their pause menu).", 16, true)
	ipl.add_theme_color_override("font_color", DIM)
	jv.add_child(ipl)
	var ih := HBoxContainer.new()
	ih.add_theme_constant_override("separation", 8)
	jv.add_child(ih)
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "e.g. 192.168.1.20"
	ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_edit.text_submitted.connect(func(_t: String) -> void: _join_ip())
	ih.add_child(ip_edit)
	ih.add_child(_button("Join by IP", _join_ip))
	_menu_show("")


func _join_ip() -> void:
	var a := ip_edit.text.strip_edges()
	if a == "":
		show_error("Type your friend's IP address first (they see it in their pause menu).")
		ip_edit.grab_focus()
		return
	_main().start_join_ip(a)


## Steam's start-up message in plain words.
func _plain_status(s: String) -> String:
	if s.begins_with("Steam OK: signed in as "):
		return "Signed in to Steam as %s." % s.trim_prefix("Steam OK: signed in as ")
	if s.begins_with("Steam skipped"):
		return "Steam is off (local test mode)."
	return "Steam isn't running, so friends can only join by IP address. Start Steam (and sign in), then press Host or Join again to play with Steam friends."


## A plank on the 3D signpost (or the fallback list) was clicked.
func _on_plank(id: String) -> void:
	match id:
		"host", "join":
			_menu_show(id)
		"creator":
			_menu_show("")
			open_creator(false)
		"settings":
			_menu_show("")
			open_settings()
		"help":
			_menu_show("")
			open_help()
		"quit":
			get_tree().quit()


## Shows the Host or Join card on the right ("" hides both); the chosen plank sticks out.
func _menu_show(which: String) -> void:
	if which != "" and ((which == "host" and host_box.visible) or (which == "join" and join_box.visible)):
		which = ""
	host_box.visible = which == "host"
	join_box.visible = which == "join"
	if diorama:
		diorama.set_selected(which)
	if title_new:   # --- art seat ---
		TitleMenu.mark(which)
	for box in [host_box, join_box]:
		if (box as Control).visible:
			UIJuice.pop_in(box)


func _main() -> Node:
	return get_parent()


func _host(steam: bool) -> void:
	_main().pending_new_ranch = new_ranch_check.button_pressed
	_main().pending_sandbox = sandbox_check.button_pressed
	_main().start_host(steam)


func _join_code() -> void:
	var code := code_edit.text.strip_edges().to_upper()
	if code == "":
		show_error("Type the code your friend sees in their pause menu (Esc), then press Join code.")
		code_edit.grab_focus()
		return
	if not Steamworks.available:
		show_error("Codes need Steam. Start Steam and restart the game, or join by IP address.")
		return
	show_error("")
	var id := Steamworks.find_by_code(_last_lobbies, code)
	if id != 0:
		_main().start_join_steam(id)
	else:
		status_label.text = "Searching for code %s..." % code
		Steamworks.request_lobby_list()
		await Steamworks.lobby_list_received
		id = Steamworks.find_by_code(_last_lobbies, code)
		if id != 0:
			_main().start_join_steam(id)
		else:
			show_error("No game found with code %s. Check the code with your friend (it's in their pause menu)." % code)


func _on_lobbies(lobbies: Array) -> void:
	_last_lobbies = lobbies
	for c in lobby_list.get_children():
		c.queue_free()
	if lobbies.is_empty():
		status_label.text = "No games found right now. Ask a friend to host, or use their code or IP address." if Steamworks.available else _plain_status(Steamworks.init_message)
		return
	status_label.text = "%d game%s found. Click one to join:" % [lobbies.size(), "" if lobbies.size() == 1 else "s"]
	lobbies.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.friend and not b.friend)
	for l in lobbies.slice(0, 5):
		var lid: int = l.id
		var members := ("  ·  %d/10" % int(l.members)) if int(l.members) > 0 else ""
		var nm := str(l.name)
		if nm.length() > 18:
			nm = nm.substr(0, 17).strip_edges() + "…"
		var txt := "%s%s%s  ·  %s" % ["Friend · " if l.friend else "", nm, members, l.code]
		var lb := _button(txt, func() -> void: _main().start_join_steam(lid))
		lb.add_theme_font_size_override("font_size", 18)
		lb.tooltip_text = "%s  (code %s)" % [str(l.name), l.code]
		lb.clip_text = true
		lb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lobby_list.add_child(lb)


func show_menu() -> void:
	in_game = false
	menu.visible = true
	if menu_panel:
		UIJuice.pop_in(menu_panel, 0.1)
	if diorama:
		diorama.refresh_player_look()
	hud.visible = false
	loading.visible = false
	_close_panel()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	status_label.text = _plain_status(Steamworks.init_message)
	name_edit.text = Settings.player_name
	if title_new:   # --- art seat --- keys and pads start on "Host a game"
		TitleMenu.focus_row("host")


func show_error(t: String) -> void:
	error_label.text = _plain_error(t)
	error_label.visible = error_label.text != ""
	if error_label.visible and is_inside_tree():
		UIJuice.wiggle(menu_panel, 0.03)


## Network / Steam errors rewritten for players (no codes, no jargon, a next step).
func _plain_error(t: String) -> String:
	if t == "":
		return ""
	if t.begins_with("Could not open port"):
		return "Couldn't start hosting: another copy of the game is already hosting on this PC. Close it and try again."
	if t.begins_with("Steam is not running") or t == "Steam is not available":
		return "Steam isn't running. Start Steam, or use \"Host without Steam\" / \"Join by IP\"."
	if t.begins_with("Could not create Steam lobby") or t.begins_with("Steam host failed") or t == "SteamMultiplayerPeer missing":
		return "Steam couldn't start the game for your friends. Restart Steam and try again, or host without Steam."
	if t.begins_with("Could not join lobby") or t.begins_with("Steam connect failed") or t == "Lobby has no host":
		return "Couldn't join that game. It may have just closed or be full. Ask your friend to host again."
	if t.begins_with("Could not start connection to") or t.begins_with("Could not connect"):
		return "Couldn't reach that game. Check the IP address, and that your friend's game is running and hosting."
	if t.begins_with("The host closed"):
		return "The host closed the game (or the connection dropped). You're back at the main menu."
	if t.begins_with("Timed out"):
		return "Connecting took too long. Check the address or code and try again."
	return t

## The loading page: a calm journal card with the place you are going to, a little sleigh
## sliding along the line and a rotating tip or ranch joke. `place` = where you are going.
func show_loading(t: String, place: String = "") -> void:
	loading.visible = true
	if place == "":
		place = "A friend's ranch" if (t.begins_with("Connecting") or t.begins_with("Joining")) else "Big Head Ranch"
	_load_place.text = place
	_load_status.text = _nice(t)
	_load_line_i = randi() % 2  # start on a tip or a joke
	_load_tip_n = randi() % LOADING_TIPS.size()
	_load_joke_n = randi() % LOADING_JOKES.size()
	_next_loading_line(false)
	_load_doodle.restart()
	# --- art seat --- building the world blocks the screen two frames from now: the card must already be all
	# there (a pop-in would be caught at its first, almost see-through frame for the whole build)
	add_to_group("loading_ui")
	_load_steps_box.modulate.a = 0.0
	for k in _load_pips.size():
		_load_pips[k].modulate = Color(0, 0, 0, 0)
	if t.begins_with("Building"):
		_load_card.modulate.a = 1.0
		_load_card.scale = Vector2.ONE
	else:
		UIJuice.pop_in(_load_card)
	# --- end art seat ---
	# joining can take a few seconds (or fail): let the player back out
	loading_cancel.visible = t.begins_with("Connecting") or t.begins_with("Joining")
	show_error("")


## --- art seat --- called by the world build between its parts (group "loading_ui", scripts/mapplan/plan_world.gd):
## the step's line shows, the pips fill in gold, and one frame is drawn by hand so the card moves while the build
## holds the main loop. Only modulate changes here: those reach the renderer at once (a new text or size would wait
## for the next ordinary frame).
func loading_step(key: String) -> void:
	if loading == null or not loading.visible or _load_steps_box == null:
		return
	var at := -1
	for k in LOAD_STEPS.size():
		if String(LOAD_STEPS[k][0]) == key:
			at = k
	if at < 0:
		return
	_load_steps_box.modulate.a = 1.0
	for k in _load_step_lbls.size():
		_load_step_lbls[k].modulate.a = 1.0 if k == at else 0.0
	for k in _load_pips.size():
		_load_pips[k].modulate = UiKit.GOLD if k < at else (UiKit.GOLD_DARK if k == at else UiKit.LINE)
	RenderingServer.force_draw()
	if "ext_art_review" in " ".join(OS.get_cmdline_user_args()):   # the art review tour keeps a picture of each step
		var img := get_viewport().get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path("res://shots/full/art_load_%02d_%s.png" % [at, key]))


## Every few seconds the line under the sleigh swaps between a tip and a ranch joke (soft fade).
func _next_loading_line(fade: bool = true) -> void:
	if not loading.visible:
		return
	var txt := ""
	if _load_line_i % 2 == 0:
		txt = "Tip:  " + String(LOADING_TIPS[_load_tip_n % LOADING_TIPS.size()])
		_load_tip_n += 1
	else:
		txt = String(LOADING_JOKES[_load_joke_n % LOADING_JOKES.size()])
		_load_joke_n += 1
	_load_line_i += 1
	if not fade:
		loading_tip.text = _nice(txt)
		loading_tip.modulate.a = 1.0
		return
	var tw := create_tween()
	tw.tween_property(loading_tip, "modulate:a", 0.0, 0.35).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: loading_tip.text = _nice(txt))
	tw.tween_property(loading_tip, "modulate:a", 1.0, 0.45).set_ease(Tween.EASE_OUT)


func enter_game() -> void:
	in_game = true
	_clock_key = -1
	_seed_n_shown = -1
	_money_shown = -1.0
	_money_quiet_ms = Time.get_ticks_msec() + 2500  # the wallet arriving from the host is not income
	menu.visible = false
	loading.visible = false
	hud.visible = true
	_close_panel()
	_refresh_hud()
	_refresh_players()
	_hint_left = 240.0
	keys_hint.visible = true
	keys_hint.modulate.a = 1.0
	if not Settings.cl_bot:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	big_message("Welcome to Big Head Ranch!", "WASD: walk  ·  Mouse: look  ·  E: use  ·  Space: jump  ·  F1: all the controls")
	# --- story seat --- Grandpa's letter is the story's (story_hud.gd opens it); the old intro card is retired
	if not StoryExt.ON and Game.day == 1 and Game.minutes < 9.0 * 60.0 and not Settings.cl_bot and Settings.cl_shot == "":
		_show_intro()


func _show_intro() -> void:
	var v := _open("intro", Vector2(720, 0))
	v.add_child(_title("A letter from Grandpa", 44))
	var loan := ""
	if Game.loan > 0:
		loan = "I'm afraid you also inherit my %s loan from Old Town Savings Bank. Sorry about that! There's no deadline, but the interest adds up, so pay it off when you can.\n\n" % Defs.money(Game.loan)
	var letter := _label("Dear kiddo,\n\nThe old ranch is yours now. The barn still stands, the chickens still cluck, and the pine lot out back has some fine Christmas trees ready to cut.\n\n" + loan + "The town could really use some help this Christmas. Mayor Mabel, Postmaster Pip, Chef Juniper and Coach Comet will all be glad to see you.\n\nBring your friends. Work together. And don't forget to have fun in the snow.\n\nLove,\nGrandpa", 19, true)
	letter.custom_minimum_size.x = 660
	v.add_child(letter)
	v.add_child(_button("Let's go!  (E uses things, F1 shows all the controls)", _close_panel))


const LOADING_TIPS := [
	"Hold the left mouse button longer for a snowball that knocks friends over.",
	"Everyone shares one ranch wallet, so spend it wisely (or not).",
	"Shops hand you crates: carry them to a car with E and drive them home.",
	"Press F1 any time to see all the controls.",
	"Sleep in a camp bed on the ranch deck. When everyone is in bed, it's morning.",
	"Wild woods round the ranch: press E at a tree to chop it. Cleared land is yours.",
	"With a gun out (Y): right mouse aims, left mouse fires, R reloads.",
	"The Golden Jingle Carp bites more at night on Frosty Pond.",
	"Press N to tune the Ranch Radio: everyone hears the same song.",
	"Stuck in a snowdrift? Esc has a button that takes you back to the ranch.",
	"Press J for the task list. Pick a job and the minimap shows the way.",
	"Press I to see everything you own, sorted into tabs.",
	"Z puts what you hold into your backpack. 1 to 6 take it out again.",
	"Out of fuel? Snowcap Gas fills you up, or the garage tows the car home.",
]

const LOADING_JOKES := [
	"Why did the scarecrow get a medal? He was outstanding in his field.",
	"What do you call a sleeping bull? A bulldozer.",
	"Why do cows wear bells? Because their horns don't work.",
	"Grandpa's first rule of ranching: never name a turkey in November.",
	"Jingle Diner's secret gravy recipe is mostly gravy. The rest is also gravy.",
	"Sleighway Motors: every sled runs on pure Christmas spirit and one good push.",
	"The chickens asked for a raise again. They were told to lay low.",
	"Overheard at Holly's General & Seed: \"Do these carrots come in a smaller orange?\"",
	"Postmaster Pip has lost only three parcels, ever. All three were fruitcakes.",
	"Nailed It Hardware: if it wobbles, we have a kit for that.",
	"The ranch goats have eaten two fence posts and one very important letter.",
	"Snowcap Gas reminds you: a full tank and a warm cocoa make any road shorter.",
]

var _load_card: Control
var _load_place: Label
var _load_status: Label
var _load_doodle: LoadingDoodle
var _load_line_i := 0
var _load_tip_n := 0
var _load_joke_n := 0
# --- art seat --- the world build is one long frame: progress the player can see while it runs (loading_step)
const LOAD_STEPS := [["plan_ground", "Shaping the valley"], ["plan_water", "Filling the lakes and creeks"],
		["plan_roads", "Laying the roads"], ["plan_junctions", "Painting the crossings"],
		["plan_lots", "Building the towns and farms"], ["plan_signs", "Putting up the road signs"],
		["plan_forest", "Planting the woods"], ["plan_traffic", "Waking up the traffic"],
		["place_signs", "Hanging the shop signs"]]
var _load_steps_box: Control
var _load_step_lbls: Array[Label] = []
var _load_pips: Array[ColorRect] = []
# --- end art seat ---


func _build_loading(root: Control) -> void:
	loading = Control.new()
	loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading.visible = false
	root.add_child(loading)
	var bg := ColorRect.new()
	bg.color = Color("#2a2420")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading.add_child(bg)
	# soft falling snow over the whole screen (drawn in code)
	var snow := LoadingSnow.new()
	snow.set_anchors_preset(Control.PRESET_FULL_RECT)
	snow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loading.add_child(snow)
	# a snow bank across the whole screen with the sleigh gliding along it
	_load_doodle = LoadingDoodle.new()
	_load_doodle.ground = true
	_load_doodle.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_load_doodle.offset_top = -190
	_load_doodle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loading.add_child(_load_doodle)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.offset_bottom = -110
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loading.add_child(cc)
	# the journal page
	var card := PanelContainer.new()
	var ps := _paper_style()
	ps.content_margin_left = 40
	ps.content_margin_right = 40
	ps.content_margin_top = 26
	ps.content_margin_bottom = 26
	if menu_new:   # --- art seat --- the kit's panel, sized with the window
		ps = UiKit.panel_box()
		ps.content_margin_left = UiKit.px(44)
		ps.content_margin_right = UiKit.px(44)
		ps.content_margin_top = UiKit.px(28)
		ps.content_margin_bottom = UiKit.px(28)
	card.add_theme_stylebox_override("panel", ps)
	card.custom_minimum_size = Vector2(UiKit.px(720) if menu_new else 700, 0)
	cc.add_child(card)
	_load_card = card
	card.resized.connect(func() -> void: card.pivot_offset = card.size * 0.5)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	var next: Label
	if menu_new:   # --- art seat --- ink and gold only (no throw-away label: an orphan label leaks at exit)
		next = UiKit.label("NEXT STOP", UiKit.T_TINY, UiKit.GOLD_DARK, "bold")
	else:
		next = _sticker("Next stop") as Label
	next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(next)
	_load_place = Label.new()
	_load_place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font_xmas:
		_load_place.add_theme_font_override("font", font_xmas)
	_load_place.add_theme_font_size_override("font_size", UiKit.px(54) if menu_new else 52)
	_load_place.add_theme_color_override("font_color", UiKit.INK if menu_new else PINE)   # --- art seat --- ink
	v.add_child(_load_place)
	_load_status = _label("", 17)
	_load_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_status.add_theme_color_override("font_color", DIM)
	v.add_child(_load_status)
	# --- art seat --- the build's steps: one line per step stacked in one place and a row of pips. They are drawn
	# with the card's first frame; during the build only their modulate changes (it reaches the screen at once,
	# without the frame's layout pass, so RenderingServer.force_draw can show it - see loading_step)
	_load_steps_box = Control.new()
	_load_steps_box.custom_minimum_size = Vector2(0, UiKit.px(30))
	_load_steps_box.modulate.a = 0.0
	for st: Array in LOAD_STEPS:
		var sl := UiKit.label(String(st[1]) + " ...", UiKit.T_BODY, UiKit.INK2)
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.set_anchors_preset(Control.PRESET_FULL_RECT)
		sl.modulate.a = 0.0
		_load_steps_box.add_child(sl)
		_load_step_lbls.append(sl)
	v.add_child(_load_steps_box)
	var pips := HBoxContainer.new()
	pips.alignment = BoxContainer.ALIGNMENT_CENTER
	pips.add_theme_constant_override("separation", UiKit.px(6))
	for _st: Array in LOAD_STEPS:
		var pip := ColorRect.new()
		pip.color = Color.WHITE
		pip.custom_minimum_size = Vector2(UiKit.px(44), UiKit.px(6))
		pip.modulate = Color(0, 0, 0, 0)
		pips.add_child(pip)
		_load_pips.append(pip)
	v.add_child(pips)
	# --- end art seat ---
	v.add_child(_dashes())
	loading_tip = _label("", 18, true)
	loading_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_tip.custom_minimum_size = Vector2(620, 54)
	loading_tip.add_theme_color_override("font_color", INK)
	v.add_child(loading_tip)
	loading_cancel = _button("Cancel", func() -> void: _main().end_session())
	loading_cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	loading_cancel.custom_minimum_size.x = 180
	v.add_child(loading_cancel)
	var t := Timer.new()
	t.wait_time = 5.0
	t.autostart = true
	t.timeout.connect(_next_loading_line)
	loading.add_child(t)


## Snow falling softly behind the loading page.
class LoadingSnow extends Control:
	var _flakes: Array[Vector3] = []   # x, y (0..1), size
	var _t := 0.0

	func _ready() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in 90:
			_flakes.append(Vector3(rng.randf(), rng.randf(), rng.randf_range(1.2, 3.6)))

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_t += delta
		for i in _flakes.size():
			var f := _flakes[i]
			f.y += delta * (0.025 + f.z * 0.012)
			if f.y > 1.03:
				f.y = -0.03
			_flakes[i] = f
		queue_redraw()

	func _draw() -> void:
		for i in _flakes.size():
			var f := _flakes[i]
			var x := fposmod(f.x + sin(_t * 0.6 + float(i)) * 0.006, 1.0) * size.x
			draw_circle(Vector2(x, f.y * size.y), f.z, Color(GameUI.CREAM, 0.18 + f.z * 0.08))


## The line on the loading page: little pines along a dashed track and a red sleigh with a
## gift that glides along it (ease in, ease out), leaving a gold trail behind; then it starts over.
class LoadingDoodle extends Control:
	var _t := 0.0
	var ground := false   # true = across the screen on a snow bank (dark loading screen)
	const LAP := 9.0

	func restart() -> void:
		_t = 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var ink := GameUI.INK
		var y := size.y - 22.0
		var x0 := 24.0
		var x1 := size.x - 24.0
		var k := fmod(_t, LAP) / LAP
		var e := k * k * (3.0 - 2.0 * k)  # smooth start and stop
		var fade := clampf(minf(k / 0.06, (1.0 - k) / 0.06), 0.0, 1.0)
		var sx := lerpf(x0 + 34.0, x1 - 30.0, e)
		if ground:
			# a soft snow bank with a gentle wave on top; the track runs along it
			y = 100.0
			var bank := PackedVector2Array([Vector2(0, size.y)])
			for i in 41:
				var bx := size.x * float(i) / 40.0
				bank.append(Vector2(bx, 72.0 + sin(float(i) * 0.7) * 4.0 + sin(float(i) * 0.23) * 6.0))
			bank.append(Vector2(size.x, size.y))
			draw_colored_polygon(bank, Color(GameUI.CREAM, 0.92))
			x0 = 40.0
			x1 = size.x - 40.0
			sx = lerpf(x0 + 34.0, x1 - 30.0, e)
		# the track: faint dashes ahead, a gold line behind the sleigh
		var x := x0
		while x < x1:
			draw_line(Vector2(x, y), Vector2(minf(x + 8.0, x1), y), Color(ink, 0.3), 2.0)
			x += 15.0
		if sx - 34.0 > x0:
			draw_line(Vector2(x0, y), Vector2(sx - 34.0, y), Color(GameUI.GOLD, 0.85 * fade), 3.0, true)
		# little snowy pines along the way
		var n_pines := maxi(6, int(size.x / 120.0)) if ground else 6
		for i in n_pines:
			var px := lerpf(x0 + 40.0, x1 - 30.0, float(i) / float(n_pines - 1))
			var h := 26.0 + float((i * 7) % 3) * 6.0
			var tree := PackedVector2Array([Vector2(px, y - 4.0 - h), Vector2(px + h * 0.42, y - 4.0), Vector2(px - h * 0.42, y - 4.0)])
			draw_colored_polygon(tree, Color(GameUI.PINE, 0.55))
			var snowcap := PackedVector2Array([Vector2(px, y - 4.0 - h), Vector2(px + h * 0.14, y - 4.0 - h * 0.66), Vector2(px - h * 0.14, y - 4.0 - h * 0.66)])
			draw_colored_polygon(snowcap, Color(GameUI.CREAM, 0.95))
		# flakes falling inside the strip
		for i in 14:
			var fx := fposmod(float(i) * 47.0 + sin(_t * 0.8 + float(i)) * 6.0, size.x)
			var fy := fposmod(float(i) * 23.0 + _t * (14.0 + float(i % 4) * 5.0), size.y - 14.0)
			draw_circle(Vector2(fx, fy), 1.6 + float(i % 3) * 0.6, Color(ink, 0.22))
		# the sleigh, with a little bob
		var bob := sin(_t * 7.0) * 1.5
		var o := Vector2(sx, y - 3.0 + bob)
		var body := PackedVector2Array([o + Vector2(-30, -6), o + Vector2(22, -6), o + Vector2(30, -26), o + Vector2(20, -24), o + Vector2(12, -14), o + Vector2(-26, -14), o + Vector2(-32, -24)])
		draw_colored_polygon(body, Color(Color("#b9442f"), fade))
		var outline := body.duplicate()
		outline.append(body[0])
		draw_polyline(outline, Color(ink, fade), 2.0, true)
		# runner: a line with a curl at the front, two struts
		draw_line(o + Vector2(-34, 0), o + Vector2(26, 0), Color(ink, fade), 2.5, true)
		draw_arc(o + Vector2(26, -6), 6.0, -PI * 0.5, PI * 0.5, 10, Color(ink, fade), 2.5, true)
		draw_line(o + Vector2(-20, -6), o + Vector2(-20, 0), Color(ink, fade), 2.0)
		draw_line(o + Vector2(12, -6), o + Vector2(12, 0), Color(ink, fade), 2.0)
		# a gift box with a ribbon
		var g := Rect2(o + Vector2(-20, -32), Vector2(18, 18))
		draw_rect(g, Color(GameUI.GOLD, fade))
		draw_rect(g, Color(ink, fade), false, 2.0)
		draw_line(g.position + Vector2(9, 0), g.position + Vector2(9, 18), Color(GameUI.PINE, fade), 3.0)
		# a puff of snow behind the runner
		for i in 3:
			var pf := fmod(_t * 3.0 + float(i) / 3.0, 1.0)
			draw_circle(o + Vector2(-38.0 - pf * 22.0, -2.0 - pf * 8.0), 3.0 + pf * 3.0, Color(GameUI.CREAM, (1.0 - pf) * 0.9 * fade))
			draw_arc(o + Vector2(-38.0 - pf * 22.0, -2.0 - pf * 8.0), 3.0 + pf * 3.0, 0.0, TAU, 12, Color(ink, (1.0 - pf) * 0.35 * fade), 1.0)


# ======================================================================== HUD
func _build_hud(root: Control) -> void:
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.visible = false
	root.add_child(hud)
	_key_re = RegEx.create_from_string("^([A-Z][A-Za-z0-9+/]{0,9}): (.+)$")
	_split_re = RegEx.create_from_string("\\s{2,}")
	# top-left: one slim line, no box: day + clock, wallet (rank and loan are on the pause card)
	var card := _hud_corner(Control.PRESET_TOP_LEFT)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	card.add_child(tv)
	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 14)
	tv.add_child(mh)
	# a small key hint for the first minutes of a session, then it fades away
	keys_hint = _label("J  journal   ·   H  what now?   ·   I  inventory   ·   F1  help" if StoryExt.ON else "J  tasks   ·   I  inventory   ·   F1  help", 14)   # --- story seat ---
	_hud_ink(keys_hint, 4)
	keys_hint.add_theme_color_override("font_color", Color(CREAM, 0.85))
	tv.add_child(keys_hint)
	clock_label = _header("Winter 1  08:00", 26)
	_hud_ink(clock_label)
	mh.add_child(clock_label)
	money_label = _label("$0", 22)
	if font_bold:
		money_label.add_theme_font_override("font", font_bold)
	_hud_ink(money_label)
	money_label.add_theme_color_override("font_color", Color("#f2b44a"))  # the one gold accent
	mh.add_child(money_label)
	money_delta = _label("", 16)
	if font_bold:
		money_delta.add_theme_font_override("font", font_bold)
	_hud_ink(money_delta, 5)
	money_delta.modulate.a = 0.0
	mh.add_child(money_delta)
	# rank and loan are not on the play screen any more; these keep the words for the pause card
	var parked := Control.new()
	parked.visible = false
	hud.add_child(parked)
	rank_label = _label("", 15)
	parked.add_child(rank_label)
	loan_label = _label("", 15)
	parked.add_child(loan_label)
	# bottom-left: two thin bars and a small line, no box
	var nc := _hud_corner(Control.PRESET_BOTTOM_LEFT)
	needs_card = nc
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 3)
	nc.add_child(nv)
	hunger_bar = _bar(nv, "Food", Color("#f2b44a"))
	energy_bar = _bar(nv, "Energy", CREAM)
	seed_label = _label("", 15)
	_hud_ink(seed_label, 6)
	nv.add_child(seed_label)
	carry_label = _label("", 15, true)
	_hud_ink(carry_label, 6)
	carry_label.custom_minimum_size.x = 470
	carry_label.visible = false
	nv.add_child(carry_label)
	# a full bar says nothing, so it stays away until there is something to see
	(hunger_bar.get_parent() as Control).visible = false
	(energy_bar.get_parent() as Control).visible = false
	Events.needs_changed.connect(func(h: float, e: float) -> void:
		_warn_bar(hunger_bar, h)
		_warn_bar(energy_bar, e)
		(hunger_bar.get_parent() as Control).visible = h < 96.0
		(energy_bar.get_parent() as Control).visible = e < 96.0)
	# holiday jobs top-right (compact: one line per job)
	var mc := _panel(hud, Control.PRESET_TOP_RIGHT, Vector2(384, 0))
	# not on the play screen any more: the tracked task sits under the minimap, the full list is
	# on the task list card. The labels stay (hidden) so everything that fills them keeps working.
	mc.visible = false
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 6)
	mc.add_child(mv)
	# a new player gets ONE clear next step here; the jobs list unfolds when the steps are done
	tut_box = VBoxContainer.new()
	tut_box.add_theme_constant_override("separation", 6)
	tut_box.visible = false
	mv.add_child(tut_box)
	tut_tag = _sticker("Getting started") as Label
	tut_box.add_child(tut_tag)
	tut_label = _label("", 17, true)
	tut_label.custom_minimum_size.x = 340
	tut_box.add_child(tut_label)
	tut_bar = ProgressBar.new()
	tut_bar.show_percentage = false
	tut_bar.max_value = Settings.TUTORIAL.size()
	tut_bar.custom_minimum_size = Vector2(340, 6)
	tut_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tfill := _flat_box(GOLD, 3)
	tfill.set_border_width_all(0)
	tfill.set_content_margin_all(0)
	var tback := _flat_box(Color(INK, 0.14), 3)
	tback.set_border_width_all(0)
	tback.set_content_margin_all(0)
	tut_bar.add_theme_stylebox_override("fill", tfill)
	tut_bar.add_theme_stylebox_override("background", tback)
	tut_box.add_child(tut_bar)
	tut_more = _label("Next up: the holiday jobs. Hide tips: Esc menu.", 14, true)
	tut_more.custom_minimum_size.x = 340
	tut_more.add_theme_color_override("font_color", DIM)
	tut_box.add_child(tut_more)
	jobs_tag = _sticker("Holiday jobs")
	mv.add_child(jobs_tag)
	mission_rich = _rich(16)
	mission_rich.custom_minimum_size.x = 340
	mv.add_child(mission_rich)
	storage_label = _label("", 15, true)
	storage_label.custom_minimum_size.x = 340
	storage_label.add_theme_color_override("font_color", DIM)
	mv.add_child(storage_label)
	mission_label = storage_label
	# "E: do something" prompt: a small dark see-through pill with key caps
	prompt_box = PanelContainer.new()
	var ps := _hud_back(12)
	ps.content_margin_left = 8
	prompt_box.add_theme_stylebox_override("panel", ps)
	prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_box.visible = false
	hud.add_child(prompt_box)
	prompt_row = HBoxContainer.new()
	prompt_row.add_theme_constant_override("separation", 8)
	prompt_box.add_child(prompt_row)
	_place_bottom(prompt_box, 104.0)
	# driving, bottom-right: the speed as plain outlined text and a thin fuel bar, no box
	car_box = _hud_corner(Control.PRESET_BOTTOM_RIGHT)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 0)
	car_box.add_child(cv)
	speed_label = _header("0 km/h", 36)
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud_ink(speed_label, 8)
	cv.add_child(speed_label)
	fuel_bar = _bar(cv, "Fuel", CREAM)
	(fuel_bar.get_parent() as HBoxContainer).alignment = BoxContainer.ALIGNMENT_END
	car_box.visible = false
	# compass markers
	compass = Control.new()
	compass.set_anchors_preset(Control.PRESET_FULL_RECT)
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(compass)
	# big message: small outlined words at the top centre that fade away, no box
	var bb := PanelContainer.new()
	bb.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	bb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bb.visible = false
	hud.add_child(bb)
	big_box = bb
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 0)
	bb.add_child(bv)
	big_msg = _header("", 30)
	big_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_ink(big_msg, 8)
	bv.add_child(big_msg)
	big_sub = _label("", 17, true)
	big_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_ink(big_sub, 6)
	bv.add_child(big_sub)
	_place_top(bb, 120.0)
	# sprint timer / drift score
	race_label = _header("", 46)
	race_label.add_theme_color_override("font_color", CREAM)
	race_label.add_theme_color_override("font_outline_color", Color(INK, 0.9))
	race_label.add_theme_constant_override("outline_size", 10)
	race_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	race_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	race_label.visible = false
	hud.add_child(race_label)
	_place_top(race_label, 64.0)
	# build palette
	# slim dark see-through strip (same look as the prompt), no paper card
	var bp := _panel(hud, Control.PRESET_CENTER_BOTTOM, Vector2(860, 0))
	var bps2 := _hud_back(12)
	bps2.content_margin_left = 16
	bps2.content_margin_right = 16
	bps2.content_margin_top = 6
	bps2.content_margin_bottom = 7
	bp.add_theme_stylebox_override("panel", bps2)
	bp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_bottom(bp, 20.0)
	var bpv := VBoxContainer.new()
	bpv.add_theme_constant_override("separation", 2)
	bp.add_child(bpv)
	var bph := HBoxContainer.new()
	bph.add_theme_constant_override("separation", 12)
	bpv.add_child(bph)
	var btag := _label("Build mode", 15)
	_hud_ink(btag, 4)
	btag.add_theme_color_override("font_color", Color("#f2b44a"))
	bph.add_child(btag)
	build_label = _label("T: build menu  ·  Esc: stop building", 14, true)   # --- build seat --- the keys of each tool are in the text below
	build_label.add_theme_color_override("font_color", Color(CREAM, 0.75))
	build_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bph.add_child(build_label)
	build_rich = _rich(15)
	build_rich.add_theme_color_override("default_color", CREAM)
	build_rich.custom_minimum_size.x = 828
	bpv.add_child(build_rich)
	bp.visible = false
	build_panel = bp
	# ranch radio "now playing" pill
	radio_pill = Label.new()
	if font_bold:
		radio_pill.add_theme_font_override("font", font_bold)
	radio_pill.add_theme_font_size_override("font_size", 15)
	_hud_ink(radio_pill, 4)
	var rps := _hud_back(14)
	radio_pill.add_theme_stylebox_override("normal", rps)
	radio_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radio_pill.visible = false
	radio_pill.resized.connect(func() -> void: radio_pill.pivot_offset = radio_pill.size * 0.5)
	hud.add_child(radio_pill)
	_place_top(radio_pill, 14.0)
	wanted_stars = WantedStars.new()
	wanted_stars.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	wanted_stars.custom_minimum_size = Vector2(170, 36)
	wanted_stars.offset_left = -85
	wanted_stars.offset_right = 85
	wanted_stars.offset_top = 58
	wanted_stars.offset_bottom = 94
	wanted_stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wanted_stars.visible = false
	hud.add_child(wanted_stars)
	Game.wanted_changed.connect(_on_wanted_changed)
	backpack_bar = PanelContainer.new()
	var bps := _hud_back(12)  # slim dark see-through strip, like the prompt
	bps.content_margin_left = 10
	bps.content_margin_right = 12
	backpack_bar.add_theme_stylebox_override("panel", bps)
	backpack_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backpack_bar.visible = false
	_bar_row = HBoxContainer.new()
	_bar_row.add_theme_constant_override("separation", 12)
	_bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backpack_bar.add_child(_bar_row)
	hud.add_child(backpack_bar)
	_place_bottom(backpack_bar, 82.0)
	# --- ui2 seat --- the hand slot replaces the numbered strip; Q opens the radial wheel
	hand_slot = HandSlot.new()
	hand_slot.name = "HandSlot"
	hud.add_child(hand_slot)
	# --- end ui2 seat ---
	Game.backpack_changed.connect(_on_backpack_changed)
	# "you are talking" pill (proximity voice)
	mic_label = Label.new()
	mic_label.text = "●  Talking: friends nearby can hear you"
	if font_bold:
		mic_label.add_theme_font_override("font", font_bold)
	mic_label.add_theme_font_size_override("font_size", 17)
	mic_label.add_theme_color_override("font_color", PINE)
	var mls := _flat_box(Color(PAPER, 0.94), 14)
	mls.content_margin_top = 4
	mls.content_margin_bottom = 5
	mic_label.add_theme_stylebox_override("normal", mls)
	mic_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mic_label.visible = false
	hud.add_child(mic_label)
	_place_bottom(mic_label, 30.0)
	# chat box (Enter)
	chat_edit = LineEdit.new()
	chat_edit.placeholder_text = "Say something to everyone (Enter: send, Esc: cancel)"
	chat_edit.max_length = 140
	chat_edit.visible = false
	chat_edit.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	chat_edit.offset_left = -380
	chat_edit.offset_right = 380
	chat_edit.offset_top = -68
	chat_edit.offset_bottom = -28
	chat_edit.text_submitted.connect(func(t: String) -> void:
		Net.send_chat(t)
		_close_chat())
	hud.add_child(chat_edit)
	# crosshair
	var ch := Label.new()
	ch.text = "·"
	ch.add_theme_font_size_override("font_size", 40)
	ch.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	ch.add_theme_color_override("font_outline_color", Color(INK, 0.5))
	ch.add_theme_constant_override("outline_size", 4)
	ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ch.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	hud.add_child(ch)
	# player list (hold Tab)
	var pl := PanelContainer.new()
	pl.visible = false
	pl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pls := _hud_back(12)
	pls.bg_color = Color(HUD_DARK, 0.62)
	pls.content_margin_left = 18
	pls.content_margin_right = 18
	pls.content_margin_top = 10
	pls.content_margin_bottom = 12
	pl.add_theme_stylebox_override("panel", pls)
	hud.add_child(pl)
	var plv := VBoxContainer.new()
	plv.add_theme_constant_override("separation", 4)
	pl.add_child(plv)
	players_title = _label("Ranchers here", 15)
	_hud_ink(players_title, 4)
	players_title.add_theme_color_override("font_color", Color("#f2b44a"))
	plv.add_child(players_title)
	players_box = _label("", 17)
	players_box.add_theme_color_override("font_color", CREAM)
	players_box.custom_minimum_size.x = 380
	plv.add_child(players_box)
	players_panel = pl
	_place_top(pl, 96.0)


## Keeps a HUD element centred horizontally, its top edge `top` px below the screen top.
func _place_top(c: Control, top: float) -> void:
	c.set_anchors_preset(Control.PRESET_CENTER_TOP)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_END
	c.offset_left = 0
	c.offset_right = 0
	c.offset_top = top
	c.offset_bottom = top


## Keeps a HUD element centred horizontally, its bottom edge `bottom` px above the screen bottom.
func _place_bottom(c: Control, bottom: float) -> void:
	c.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN
	c.offset_left = 0
	c.offset_right = 0
	c.offset_top = -bottom
	c.offset_bottom = -bottom


func _rich(size: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	return r


## Bars turn berry red when they run low (food / energy / fuel).
func _warn_bar(pb: ProgressBar, value: float) -> void:
	var fill := pb.get_theme_stylebox("fill") as StyleBoxFlat
	if fill == null or not pb.has_meta("col"):
		return
	var low := value < 20.0
	fill.bg_color = DANGER if low else (pb.get_meta("col") as Color)
	if low and not pb.has_meta("warned"):
		pb.set_meta("warned", true)
		UIJuice.wiggle(pb.get_parent() as Control, 0.05)
	elif not low:
		pb.remove_meta("warned")


## Shows "E: Till soil   Q: change seed" as key caps + plain words.
func _set_prompt(t: String) -> void:
	if t == _prompt_text or prompt_row == null:
		return
	_prompt_text = t
	if _prompt_tw and _prompt_tw.is_valid():
		_prompt_tw.kill()
	if t == "":
		# fades out quickly with its words still on it
		if prompt_box.visible and is_inside_tree():
			_prompt_tw = create_tween()
			_prompt_tw.tween_property(prompt_box, "modulate:a", 0.0, 0.1)
			_prompt_tw.tween_callback(prompt_box.hide)
		else:
			prompt_box.visible = false
		return
	for c in prompt_row.get_children():
		prompt_row.remove_child(c)
		c.queue_free()
	if not prompt_box.visible:
		prompt_box.modulate.a = 0.0
	prompt_box.visible = true
	if prompt_box.modulate.a < 1.0:
		if is_inside_tree():
			_prompt_tw = create_tween()
			_prompt_tw.tween_property(prompt_box, "modulate:a", 1.0, 0.12)
		else:
			prompt_box.modulate.a = 1.0
	var parts := _split_re.sub(_nice(t.strip_edges()), "\n", true).split("\n", false)
	for i in parts.size():
		var part := String(parts[i])
		if i > 0:
			var dot := _label("·", 16)
			_hud_ink(dot, 4)
			dot.add_theme_color_override("font_color", Color(CREAM, 0.6))
			prompt_row.add_child(dot)
		var m := _key_re.search(part)
		var words := _label(m.get_string(2) if m else part, 16)
		_hud_ink(words, 4)
		if m:
			prompt_row.add_child(_key_cap(m.get_string(1), true))
		prompt_row.add_child(words)
	_place_bottom(prompt_box, prompt_box.offset_bottom * -1.0)


## A dark ink key cap with a cream letter ("E", "Q", "R"...).
func _key_cap(k: String, light: bool = false) -> Label:
	var l := Label.new()
	l.text = k
	if font_bold:
		l.add_theme_font_override("font", font_bold)
	# light = the small cream cap for the play screen; dark = the ink cap on paper cards
	l.add_theme_font_size_override("font_size", 14 if light else 17)
	l.add_theme_color_override("font_color", INK if light else CREAM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = CREAM if light else INK
	sb.border_color = Color("#b8a788") if light else Color("#1e140e")
	sb.border_width_bottom = 2 if light else 3
	sb.set_corner_radius_all(5 if light else 6)
	sb.content_margin_left = 6 if light else 8
	sb.content_margin_right = 6 if light else 8
	sb.content_margin_top = 0
	sb.content_margin_bottom = 2
	l.add_theme_stylebox_override("normal", sb)
	l.custom_minimum_size.x = 24 if light else 30
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


## A thin play-screen bar with a small outlined label in front of it, no box.
func _bar(parent: Control, text: String, col: Color) -> ProgressBar:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(h)
	var l := _label(text, 14)
	_hud_ink(l, 6)
	l.custom_minimum_size.x = 54
	h.add_child(l)
	var pb := ProgressBar.new()
	pb.min_value = 0
	pb.max_value = 100
	pb.value = 100
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(120, 7)
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = col
	fill.set_corner_radius_all(4)
	pb.add_theme_stylebox_override("fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(HUD_DARK, 0.7)
	back.set_corner_radius_all(5)
	back.set_expand_margin_all(2.0)  # a thin dark rim keeps the bar readable on snow
	pb.add_theme_stylebox_override("background", back)
	pb.set_meta("col", col)
	h.add_child(pb)
	return pb


func _refresh_hud() -> void:
	if money_label == null:
		return
	_money_to(Game.wallet)
	var into := Game.xp % Defs.XP_PER_RANK
	rank_label.text = "Ranch rank %d  ·  %d/%d points to rank %d" % [Game.rank(), into, Defs.XP_PER_RANK, Game.rank() + 1]
	loan_label.text = "Bank loan left: %s" % Defs.money(Game.loan)
	loan_label.visible = Game.loan > 0
	mission_rich.text = _jobs_text()
	_fold_jobs()
	var inv: Array[String] = []
	for k in ["carrot", "potato", "cabbage", "wheat", "egg", "duck_egg", "milk", "goat_milk", "wool", "feed"]:
		var c := int(Game.inventory.get(k, 0))
		if c > 0:
			inv.append("%s %d" % [Defs.item_name(k), c])
	storage_label.text = "In ranch storage: " + (", ".join(inv) if inv.size() > 0 else "nothing yet")


## Getting started: the one next step for a new player, on top of the jobs card (top right),
## with a thin gold line that fills as the steps are done. Per player, nothing is sent.
func _refresh_tips() -> void:
	var total := Settings.TUTORIAL.size()
	var step := Settings.tutorial_step
	var first := _tut_step < 0
	_tut_step = step
	var on := step < total
	tut_box.visible = on
	if on:
		tut_tag.text = "GETTING STARTED  ·  STEP %d OF %d" % [step + 1, total]
		tut_label.text = _nice(str(Settings.TUTORIAL[step][1]))
		if first or not is_inside_tree():
			tut_bar.value = step
		else:
			create_tween().tween_property(tut_bar, "value", float(step), 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			UIJuice.pop_in(tut_label, 0.0, 0.0)
	_fold_jobs()


## While the first steps are still open the jobs list is folded away, so a new player reads one
## thing at a time. A timed job that is running (Tree Rush, Gift Run) always shows.
func _fold_jobs() -> void:
	if jobs_tag == null or tut_box == null:
		return
	var busy := false
	for k: String in ["tree_rush", "gift_run"]:
		var m: Dictionary = Game.missions.get(k, {})
		if str(m.get("state", "")) == "active":
			busy = true
	var fold := tut_box.visible and not busy
	var was_folded := not jobs_tag.visible
	jobs_tag.visible = not fold
	mission_rich.visible = not fold
	storage_label.visible = not fold
	tut_more.visible = fold
	if was_folded and not fold and in_game and is_inside_tree():
		UIJuice.pop_in(mission_rich, 0.05, 0.0)
		UIJuice.pop_in(storage_label, 0.1, 0.0)


## The wallet counts up or down to its new amount (never jumps) and the change is written
## next to it for a moment: "+$340" in green, "−$1,200" in red. Display only: the real
## amount is Game.wallet, kept by the host.
func _money_to(cents: int) -> void:
	var quiet := _money_shown < 0.0 or not in_game or Time.get_ticks_msec() < _money_quiet_ms
	if quiet or not is_inside_tree():
		if _money_tw and _money_tw.is_valid():
			_money_tw.kill()
		_money_goal = cents
		_money_shown = float(cents)
		money_label.text = Defs.money(cents)
		return
	if cents == _money_goal:
		return
	var change := cents - _money_goal
	_money_goal = cents
	if _money_tw and _money_tw.is_valid():
		_money_tw.kill()
	var gap := absf(float(cents) - _money_shown)
	_money_tw = create_tween()
	_money_tw.tween_method(func(c: float) -> void:
		_money_shown = c
		money_label.text = Defs.money(int(round(c))), _money_shown, float(cents), clampf(0.3 + gap / 400000.0, 0.3, 0.9)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# changes that arrive close together (selling a whole crate) add up in one note
	if money_delta.modulate.a <= 0.01 or signi(change) != signi(_delta_sum):
		_delta_sum = 0  # earning and spending never mix in one note
	_delta_sum += change
	if absi(_delta_sum) < 100:
		return  # less than a dollar: the counter moving is enough
	money_delta.text = ("+" if _delta_sum > 0 else "−") + Defs.money(absi(_delta_sum))
	money_delta.add_theme_color_override("font_color", CREAM if _delta_sum > 0 else DANGER.lightened(0.35))
	if _delta_tw and _delta_tw.is_valid():
		_delta_tw.kill()
	_delta_tw = create_tween()
	_delta_tw.tween_property(money_delta, "modulate:a", 1.0, 0.15)
	_delta_tw.tween_interval(1.8)
	_delta_tw.tween_property(money_delta, "modulate:a", 0.0, 0.5)


## The holiday jobs, one short line each: "✓ Tree Rush · see Mayor Mabel (town square)".
func _jobs_text() -> String:
	var lines: Array[String] = []
	var tr: Dictionary = Game.missions.get("tree_rush", {})
	var gr: Dictionary = Game.missions.get("gift_run", {})
	var done: Array = Game.missions.get("done", [])
	if tr.get("state", "") == "active":
		lines.append(_job_line("Tree Rush", "%d/%d trees delivered · %s left" % [int(tr.delivered), int(tr.target), _hours_left(float(tr.deadline))], false, true))
	else:
		lines.append(_job_line("Tree Rush", "see Mayor Mabel (town square)", done.has("tree_rush"), false))
	if gr.get("state", "") == "active":
		lines.append(_job_line("Gift Run", "%d mailboxes to go · %s left" % [(gr.left as Array).size(), _hours_left(float(gr.deadline))], false, true))
	else:
		lines.append(_job_line("Gift Run", "see Pip at the post office", done.has("gift_run"), false))
	if done.has("lights"):
		lines.append(_job_line("Light It Up", "the ranch is glowing!", true, false))
	else:
		lines.append(_job_line("Light It Up", "%d/%d lights at the ranch (T)" % [Game.light_count(), int(Game.missions.get("lights", {}).get("target", 6))], false, false))
	var sp: Dictionary = Game.missions.get("sprint", {})
	var rec := ""
	if float(sp.get("record", 0.0)) > 0.0:
		var r := float(sp.record)
		rec = " · best %d:%04.1f" % [int(r) / 60, fmod(r, 60.0)]
	lines.append(_job_line("Snowy Sprint", "one lap of the loop under 2:20%s" % rec, done.has("sprint"), false))
	if done.has("feast"):
		lines.append(_job_line("Christmas Feast", "festival every night at 20:00", true, false))
	else:
		lines.append(_job_line("Christmas Feast", "Chef Juniper needs %s" % Game.feast_missing_text(), false, false))
	var dr: Dictionary = Game.missions.get("drift", {})
	var dim := DIM.to_html(false)
	if int(dr.get("best", 0)) > 0:
		lines.append("[color=#%s]Best drift: %d by %s (1000+ pays a bonus)[/color]" % [dim, int(dr.best), _bb_safe(str(dr.by))])
	else:
		lines.append("[color=#%s]Drift on Frosty Pond: 1000+ pays a bonus[/color]" % dim)
	return "\n".join(lines)


func _job_line(job: String, what: String, is_done: bool, active: bool) -> String:
	var tick := "[color=#%s]✓[/color] " % PINE.to_html(false) if is_done else ""
	var name_col := (PINE if active else INK).to_html(false)
	return "%s[color=#%s][b]%s:[/b][/color] %s" % [tick, name_col, job, _bb_safe(what)]


func _hours_left(deadline: float) -> String:
	var left := maxf(deadline - Game.abs_hours(), 0.0)
	return "%dh %02dm" % [int(left), int(fmod(left, 1.0) * 60.0)]


## Player names / free text inside BBCode: no tags allowed.
func _bb_safe(t: String) -> String:
	return t.replace("[", "(").replace("]", ")")


func _refresh_players() -> void:
	if players_box == null:
		return
	var lines: Array[String] = []
	var sb: Dictionary = Game.missions.get("snowball", {})
	for id in Net.players:
		var nm: String = Net.players[id].name
		lines.append("•  %s%s   ·   snowball points: %d" % [nm, "  (host)" if id == 1 else "", int(sb.get(nm, 0))])
	if Steamworks.lobby_id != 0:
		lines.append("")
		lines.append("Code for friends: %s" % Steamworks.lobby_code(Steamworks.lobby_id))
	players_box.text = "\n".join(lines)
	players_title.text = "Ranchers here (%d)" % Net.players.size()


var _clock_key := -1
var _seed_shown := "-"
var _seed_n_shown := -1


func _process(delta: float) -> void:
	if not in_game:
		return
	_set_prompt("" if open_panel != "" else _prompt_want)
	# the clock and the seed line are rebuilt only when what they say changes (not every picture)
	var clock_key := Game.day * 1440 + int(Game.minutes)
	if clock_key != _clock_key:
		_clock_key = clock_key
		clock_label.text = Game.clock_text()
	var w := get_tree().get_first_node_in_group("world")
	var sd := ""
	var sd_n := 0
	if w:
		sd = w.selected_seed()
		sd_n = int(Game.inventory.get(sd, 0))
	if sd != _seed_shown or sd_n != _seed_n_shown:
		_seed_shown = sd
		_seed_n_shown = sd_n
		seed_label.text = ("%s ×%d   (hold Q: Seeds)" % [Defs.item_name(sd), sd_n]) if w else ""   # --- ui2 seat --- the seed is a slice of the wheel now
	if Settings.tutorial_step != _tut_step:
		_refresh_tips()
	var p := get_tree().get_first_node_in_group("local_player") as Player
	if p and p.seat_vehicle and is_instance_valid(p.seat_vehicle):
		var v := p.seat_vehicle as Vehicle
		car_box.visible = true
		speed_label.text = "%d km/h" % int(v.net_velocity().length() * 3.6)
		fuel_bar.value = v.fuel * 100.0
		_warn_bar(fuel_bar, fuel_bar.value)
		(fuel_bar.get_parent() as Control).visible = v.vtype != "sled"  # no engine, no tank
	else:
		car_box.visible = false
	if Engine.get_process_frames() % 12 == 0:
		var inside := p != null and StoreInteriors.room_of(p.global_position) != ""
		if inside and not _was_inside:
			_big_t = minf(_big_t, 1.0)  # walking into a store: a banner still up fades away
		_was_inside = inside
	if _hint_left > 0.0:
		_hint_left -= delta
		keys_hint.modulate.a = clampf(_hint_left / 2.0, 0.0, 1.0)
		keys_hint.visible = _hint_left > 0.0
	if _big_t > 0.0:
		_big_t -= delta
		_big_age += delta
		big_box.modulate.a = minf(clampf(_big_t, 0.0, 1.0), clampf(_big_age / 0.2, 0.0, 1.0))
		if _big_t <= 0.0:
			big_box.visible = false
	_update_compass(w)
	var pv: Vehicle = p.seat_vehicle as Vehicle if p and p.seat_vehicle and is_instance_valid(p.seat_vehicle) else null
	if pv and pv.drift_score > 20.0 and Poi.hud == "" and not (w and w.sprint and w.sprint.racing):
		race_label.visible = true
		race_label.text = "DRIFT  %d" % int(pv.drift_score)
	elif w and w.sprint and w.sprint.racing:
		race_label.visible = true
		race_label.text = "%d:%05.2f   ·   arch %d/%d" % [int(w.sprint.time) / 60, fmod(w.sprint.time, 60.0), w.sprint.next_cp, Sprint.CHECKPOINTS]
	elif Poi.hud != "":
		race_label.visible = true
		race_label.text = Poi.hud
	else:
		race_label.visible = false
	mic_label.visible = p != null and p.voice != null and p.voice.talking and not chat_edit.visible
	var bm: BuildMode = p.build if p else null
	build_panel.visible = bm != null and bm.active
	if bm and bm.active:
		# --- build seat --- what is picked, what it costs, the keys, and in red why the ghost is red
		var bt := bm.bar_text()
		if build_rich.text != bt:
			build_rich.text = bt
	players_panel.visible = Input.is_action_pressed("player_list") and open_panel == ""
	if players_panel.visible and big_box.visible:
		big_box.modulate.a = 0.0  # the list and the banner share the same spot: the list wins while Tab is held
	if players_panel.visible and Engine.get_process_frames() % 20 == 0:
		_refresh_players()
	_layout_stack()
	if int(Time.get_ticks_msec() / 500) % 2 == 0:
		_refresh_hud_timer()


## Top-centre items stack without overlapping: radio pill, wanted stars, race timer, banner.
## Bottom-centre: the prompt sits above the build palette / backpack strip.
func _layout_stack() -> void:
	var y := 14.0
	if radio_pill.visible:
		y += radio_pill.size.y + 8.0
	if wanted_stars.visible:
		wanted_stars.offset_top = y
		wanted_stars.offset_bottom = y + 36.0
		y += 42.0
	if race_label.visible:
		if race_label.offset_top != y:
			_place_top(race_label, y)
		y += race_label.size.y + 6.0
	var bt := maxf(y + 6.0, 104.0)
	if big_box.offset_top != bt:
		_place_top(big_box, bt)
	var pb := 104.0 if hand_slot == null else 132.0   # --- ui2 seat --- prompts sit above the hand slot
	if build_panel.visible:
		pb = maxf(pb, build_panel.size.y + 40.0)
	if backpack_bar.visible:
		pb = maxf(pb, 82.0 + backpack_bar.size.y + 10.0)
	# a long prompt would slide under the corner cards: lift it above them instead
	if prompt_box.visible and needs_card:
		var vs := get_viewport().get_visible_rect().size
		var half := prompt_box.size.x * 0.5 + 12.0
		if vs.x * 0.5 - half < needs_card.position.x + needs_card.size.x:
			pb = maxf(pb, vs.y - needs_card.position.y + 10.0)
		if car_box.visible and vs.x * 0.5 + half > car_box.position.x:
			pb = maxf(pb, vs.y - car_box.position.y + 10.0)
	if absf(prompt_box.offset_bottom + pb) > 0.5:
		_place_bottom(prompt_box, pb)
	# notes stack above the minimap, which slides up 128 px while driving
	var tb := -TOAST_ABOVE_MAP - (128.0 if car_box.visible else 0.0)
	if absf(toast_box.offset_bottom - tb) > 0.5:
		toast_box.offset_bottom = tb
		toast_box.offset_top = tb
	if build_panel.visible and backpack_bar.visible:
		_place_bottom(backpack_bar, build_panel.size.y + 30.0)
	elif backpack_bar.offset_bottom != -82.0:
		_place_bottom(backpack_bar, 82.0)


var _last_hud_refresh := 0


func _refresh_hud_timer() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_hud_refresh > 1000:
		_last_hud_refresh = now
		_refresh_hud()


## Mission markers ("▼ Mayor Mabel 120 m") that point at targets, reusing their labels.
func _update_compass(w: Node) -> void:
	var targets: Array = []
	var cam := get_viewport().get_camera_3d()
	if w != null and cam != null:
		targets = w.mission_targets()
	while _compass_pool.size() < targets.size():
		var nl := Label.new()
		nl.add_theme_font_size_override("font_size", 18)
		if font_bold:
			nl.add_theme_font_override("font", font_bold)
		nl.add_theme_color_override("font_color", Color("#ffd98a"))
		nl.add_theme_color_override("font_outline_color", INK)
		nl.add_theme_constant_override("outline_size", 8)
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		compass.add_child(nl)
		_compass_pool.append(nl)
	for i in _compass_pool.size():
		_compass_pool[i].visible = i < targets.size()
	if targets.is_empty():
		return
	var vp := get_viewport().get_visible_rect().size
	for i in targets.size():
		var t: Array = targets[i]
		var pos: Vector3 = t[1]
		var dist := cam.global_position.distance_to(pos)
		var sp: Vector2
		if cam.is_position_behind(pos):
			var dir := (cam.global_transform.basis.inverse() * (pos - cam.global_position))
			sp = Vector2(vp.x * 0.5 - signf(dir.x) * vp.x * 0.42, vp.y * 0.72)
		else:
			sp = cam.unproject_position(pos + Vector3(0, 3, 0))
		var l := _compass_pool[i]
		var txt := "▼ %s  %d m" % [t[0], int(dist)]
		if l.text != txt:
			l.text = txt
		var half := l.size.x * 0.5
		sp = sp.clamp(Vector2(24.0 + half, 70.0), vp - Vector2(24.0 + half, 120.0))
		l.position = sp - Vector2(half, 0)


# ======================================================================== toasts / messages
const TOAST_ABOVE_MAP := 268.0   # the minimap disc + its line take the bottom 258 px of the right side


func _build_toasts(root: Control) -> void:
	toast_box = VBoxContainer.new()
	# bottom-right, stacked upward from just above the minimap (see _layout_stack: it moves up
	# with the minimap while you drive), so notes never cover the map
	toast_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	toast_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast_box.offset_left = -356
	toast_box.offset_right = -16
	toast_box.offset_top = -TOAST_ABOVE_MAP
	toast_box.offset_bottom = -TOAST_ABOVE_MAP
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_box.alignment = BoxContainer.ALIGNMENT_END
	toast_box.add_theme_constant_override("separation", 0)  # each note brings its own gap (see toast)
	root.add_child(toast_box)


func toast(text: String) -> void:
	if toast_box == null:
		return
	print("[toast] ", text)
	if text.begins_with("Build mode:"):
		return  # the build bar at the bottom already shows these controls
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _hud_back(10))
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _label(text, 15, true)
	_hud_ink(l, 4)
	l.custom_minimum_size.x = 300
	pc.add_child(l)
	# the note sits in a slot; when it has faded, the slot closes smoothly so the notes below glide up
	var slot := MarginContainer.new()
	slot.add_theme_constant_override("margin_bottom", 4)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(pc)
	toast_box.add_child(slot)
	UIJuice.pop_in(pc, 0.0, 0.6)
	while toast_box.get_child_count() > 5:
		toast_box.get_child(0).free()
	var tw := slot.create_tween()
	tw.tween_interval(4.5)
	tw.tween_property(pc, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func() -> void:
		slot.custom_minimum_size.y = slot.size.y
		slot.add_theme_constant_override("margin_bottom", 0)
		pc.queue_free())
	tw.tween_property(slot, "custom_minimum_size:y", 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(slot.queue_free)


## The backpack strip: one numbered pocket per thing, shown only while the backpack holds
## something. The number is the key that takes that thing out.
func _on_backpack_changed(peer: int) -> void:
	if peer != Net.my_id() or backpack_bar == null:
		return
	var cap := Game.backpack_cap(peer)
	var items := Game.backpack_items(peer)
	for c in _bar_row.get_children():
		_bar_row.remove_child(c)
		c.queue_free()
	backpack_bar.visible = cap > 0 and not items.is_empty() and hand_slot == null   # --- ui2 seat --- the hand slot and the wheel show this now
	if backpack_bar.visible:
		var compact := cap > 6   # --- items seat --- the 9 and 12 slot backpacks: icon and count only, keys 1-9 and 0
		for i in mini(cap, 12):
			var chip := HBoxContainer.new()
			chip.add_theme_constant_override("separation", 5)
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var kc := _key_cap(str((i + 1) % 10) if i < 10 else "I", true)
			chip.add_child(kc)
			if i < items.size():
				var it := String(items[i])
				chip.add_child(ItemIcon.make(ItemIcon.icon_of(ItemIcon.base_item(it)), 22.0))
				var nm := _nice(Defs.carry_name(it))
				if compact:
					var parts := it.split(":")
					nm = ("x%s" % parts[2]) if parts.size() > 2 and parts[0] != "food" and int(parts[2]) > 1 else ""
				if nm.length() > 15:
					nm = nm.substr(0, 14).strip_edges() + "…"
				var nl := _label(nm, 15)
				_hud_ink(nl, 4)
				chip.add_child(nl)
			else:
				kc.modulate.a = 0.4  # an empty pocket: just its faint number
			_bar_row.add_child(chip)
	_inv_changed()


## Something the inventory card shows has changed: redraw it once, if it is open.
func _inv_changed() -> void:
	if open_panel != "inventory" or _inv_pending:
		return
	_inv_pending = true
	(func() -> void:
		_inv_pending = false
		if open_panel == "inventory":
			open_inventory()).call_deferred()


## 1 to 6 (also on the number pad) are the backpack pockets; -1 for any other key.
func _slot_of_key(ev: InputEventKey) -> int:
	var k: int = ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
	var top := 5 if Game.backpack_cap(Net.my_id()) <= 6 else 8   # --- items seat --- 1-9 and 0 with a bigger backpack
	if k >= KEY_1 and k <= KEY_1 + top:
		return k - KEY_1
	if k >= KEY_KP_1 and k <= KEY_KP_1 + top:
		return k - KEY_KP_1
	if top == 8 and (k == KEY_0 or k == KEY_KP_0):
		return 9
	return -1


func _inv_shows(cat: String) -> bool:
	return _inv_tab == "all" or cat == _inv_tab


func _inv_fits(item: String) -> bool:
	return _inv_shows(ItemIcon.cat_of(item))


func _tab_button(text: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	b.add_theme_font_size_override("font_size", 18)
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER2 if on else Color(PAPER2, 0.0)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.border_color = GOLD if on else Color(INK, 0.16)
	sb.border_width_bottom = 3
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	var hov := sb.duplicate() as StyleBoxFlat
	if not on:
		hov.bg_color = Color(PAPER2, 0.6)
	for k in ["normal", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(k, sb)
	b.add_theme_stylebox_override("hover", hov)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, TEXT if on else Color(INK, 0.74))
	return b


## One line of the inventory card: [key] doodle, name, a few words, and a button when there is
## something to do with it.
func _inv_row(icon: String, item_name: String, detail: String, btn: String = "", cb: Callable = Callable(), key: String = "") -> Control:
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PAPER2, 0.5)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 12
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	box.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	box.add_child(h)
	if key != "":
		h.add_child(_key_cap(key))
	h.add_child(ItemIcon.make(icon, 34.0))
	var nm := _label(item_name, 20)
	if font_bold:
		nm.add_theme_font_override("font", font_bold)
	h.add_child(nm)
	var dt := _label(detail, 17, true)
	dt.add_theme_color_override("font_color", Color(INK, 0.78))
	dt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dt.custom_minimum_size.x = 220
	dt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(dt)
	if btn != "":
		var b := _button(btn, cb)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.custom_minimum_size.x = 150
		h.add_child(b)
	return box


## The inventory card (I): what you hold, your backpack, what is always with you and the shared
## ranch storage, sorted into tabs. A new item picks its tab with "kind" (tool, weapon, toy,
## drink, food...) or a "cat" field in its Defs.ITEMS row: see ItemIcon.cat_of().
func open_inventory() -> void:
	if BackpackScreen.ON:   # --- ui2 seat --- the backpack screen on the kit (grid, card, drag to move)
		BackpackScreen.open(self)
		return
	var keep := 0
	if open_panel == "inventory" and _inv_scroll != null and is_instance_valid(_inv_scroll):
		keep = _inv_scroll.scroll_vertical
	var v := _open("inventory", Vector2(880, 0))
	_inv_scroll = v.get_parent().get_parent() as ScrollContainer
	# the title and the tabs are pinned above the scrolling part, so the tabs never scroll away
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_inv_scroll.get_parent().add_child(head)
	_inv_scroll.get_parent().move_child(head, 0)
	head.add_child(_title("Inventory", 46))
	var me := Net.my_id()
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	head.add_child(tabs)
	var picked: Button = null
	for t: Array in ItemIcon.TABS:
		var id := String(t[0])
		var tb := _tab_button(String(t[1]), id == _inv_tab, func() -> void:
			_inv_tab = id
			open_inventory())
		tabs.add_child(tb)
		if id == _inv_tab:
			picked = tb
	var shown := 0
	# --- in your hands
	var held := String(Game.carry.get(me, ""))
	var cap := Game.backpack_cap(me)
	if held != "" and _inv_fits(ItemIcon.base_item(held)):
		var how := "X: drop it"
		if held.begins_with("food:"):
			var bites := int(held.split(":")[2]) if held.split(":").size() > 2 else 1
			how = "Left mouse: take a bite (%d left)" % bites
		elif held.begins_with("goods:"):
			how = "A crate: carry it to a vehicle or into the ranch storage (E)"
		if Defs.stashable(held) and cap > 0:
			how += " · Z: into the backpack"
		v.add_child(_sticker("In your hands"))
		v.add_child(_inv_row(ItemIcon.icon_of(ItemIcon.base_item(held)), Defs.carry_name(held), how))
		shown += 1
	# --- backpack
	var items := Game.backpack_items(me)
	if cap <= 0:
		if _inv_tab == "all":
			v.add_child(_sticker("Backpack"))
			v.add_child(_label("No backpack yet. Cozy Threads in town sells them.", 18, true))
	else:
		var rows: Array[int] = []
		for i in items.size():
			if _inv_fits(ItemIcon.base_item(String(items[i]))):
				rows.append(i)
		if _inv_tab == "all" or not rows.is_empty():
			v.add_child(_sticker("Backpack (%d of %d)" % [items.size(), cap]))
		for i in rows:
			var it := String(items[i])
			var slot := i
			var what := "A crate: for the ranch storage, a vehicle or a store"
			if it.begins_with("food:"):
				var left := int(it.split(":")[2]) if it.split(":").size() > 2 else 1
				what = "%d bite%s left" % [left, "" if left == 1 else "s"]
			elif it.begins_with("item:"):   # --- items seat ---
				what = "Small things of one kind stack in one pocket"
			var take := func() -> void: Game.request("stash_take", [slot])
			v.add_child(_inv_row(ItemIcon.icon_of(ItemIcon.base_item(it)), Defs.carry_name(it), what, "Take out" if held == "" else "Swap", take, str(i + 1)))
			shown += 1
		if _inv_tab == "all" and items.is_empty():
			v.add_child(_label("Empty. Hold some food or a crate and press Z to put it away.", 18, true))
	# --- always with you
	var w := get_tree().get_first_node_in_group("world")
	var always: Array = []
	if _inv_shows("tool"):
		always.append(_inv_row("tool", "Build hammer", "T: build houses, fences and ranch buildings (wood and stone: Nailed It Hardware)"))   # --- build seat ---
		always.append(_inv_row("fish", "Fishing rod", "E at a hole in the ice on Frosty Pond"))
	if _inv_shows("toy"):
		always.append(_inv_row("toy", "Snowballs", "Left mouse: throw one (hold longer for a knock-down throw)"))
	if _inv_shows("ranch") and w:
		var sd: String = w.selected_seed()
		var next_seed := func() -> void:
			w.cycle_seed()
			open_inventory()
		always.append(_inv_row("seed", "Seed bag", "Planting now: %s (%d in the ranch storage)" % [Defs.item_name(sd), int(Game.inventory.get(sd, 0))], "Next seed (Q)", next_seed))
	if not always.is_empty():
		v.add_child(_sticker("Always with you"))
		for r: Control in always:
			v.add_child(r)
		shown += always.size()
	# --- ranch storage (shared)
	var stored: Array = []
	for k in Game.inventory:
		if int(Game.inventory[k]) > 0 and _inv_fits(String(k)):
			stored.append(String(k))
	stored.sort_custom(func(a: String, b: String) -> bool:
		var ca := _inv_tab_order(ItemIcon.cat_of(a))
		var cb2 := _inv_tab_order(ItemIcon.cat_of(b))
		return ca < cb2 if ca != cb2 else Defs.item_name(a).naturalnocasecmp_to(Defs.item_name(b)) < 0)
	if not stored.is_empty():
		v.add_child(_sticker("Ranch storage (shared by everyone)"))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 28)
		grid.add_theme_constant_override("v_separation", 6)
		v.add_child(grid)
		for k: String in stored:
			var cell := HBoxContainer.new()
			cell.add_theme_constant_override("separation", 10)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.add_child(ItemIcon.make(ItemIcon.icon_of(k), 28.0))
			var nm := _label(Defs.item_name(k), 19)
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm.clip_text = true
			cell.add_child(nm)
			var cnt := _label("×%d" % int(Game.inventory[k]), 19)
			if font_bold:
				cnt.add_theme_font_override("font", font_bold)
			cell.add_child(cnt)
			grid.add_child(cell)
		shown += stored.size()
		if _inv_tab == "all":
			var note := _label("The ranch uses these straight from the storage: seeds when you plant, feed at the troughs, kits in build mode, snacks from the fridge in the ranch house.", 16, true)
			note.add_theme_color_override("font_color", Color(INK, 0.78))
			v.add_child(note)
	if shown == 0:
		v.add_child(_label("Nothing of this kind yet.", 19))
	v.add_child(_button("Close (Esc)", _close_panel))
	if _kb_nav and picked:
		picked.grab_focus.call_deferred()
	if keep > 0:
		var sc := _inv_scroll
		get_tree().create_timer(0.05).timeout.connect(func() -> void:
			if is_instance_valid(sc):
				sc.scroll_vertical = keep)


func _inv_tab_order(cat: String) -> int:
	for i in ItemIcon.TABS.size():
		if String(ItemIcon.TABS[i][0]) == cat:
			return i
	return 99


func _on_wanted_changed() -> void:
	var me := Net.my_id()
	var n := Game.wanted_stars(me)
	if n > wanted_stars.stars and wanted_stars.is_inside_tree():
		UIJuice.wiggle(wanted_stars)
	wanted_stars.stars = n
	wanted_stars.searching = bool(Game.wanted_lost.get(me, false))
	wanted_stars.visible = n > 0
	wanted_stars.queue_redraw()


## Sheriff wanted level: gold stars on a paper pill; they blink while the police have lost you.
class WantedStars extends Control:
	var stars := 0
	var searching := false
	var _t := 0.0

	func _process(delta: float) -> void:
		if visible:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		# no paper pill: just the stars, with a dark rim so they read on snow and at night
		var dim := searching and fmod(_t, 0.8) < 0.4
		for i in Defs.MAX_WANTED:
			var c := Vector2(w * (float(i) + 0.5) / float(Defs.MAX_WANTED), h * 0.5)
			var pts := PackedVector2Array()
			for k in 10:
				var a := -PI * 0.5 + float(k) * PI / 5.0
				var r := 14.0 if k % 2 == 0 else 6.2
				pts.append(c + Vector2(cos(a), sin(a)) * r)
			var lit := i < stars and not dim
			draw_colored_polygon(pts, Color("#f2b33d") if lit else Color(GameUI.HUD_DARK, 0.35))
			pts.append(pts[0])
			draw_polyline(pts, Color(GameUI.HUD_DARK, 0.9) if lit else Color(GameUI.CREAM, 0.45), 2.5, true)


func big_message(title: String, sub: String) -> void:
	title = _nice(title)
	sub = _nice(sub)
	big_msg.text = title
	var bad := title.begins_with("BUSTED") or title.begins_with("WANTED") or title.begins_with("You fainted")
	big_msg.add_theme_color_override("font_color", DANGER.lightened(0.35) if bad else CREAM)
	big_sub.text = sub
	big_sub.visible = sub != ""
	var tw := 0.0
	if font_body:
		tw = (font_bold if font_bold else font_body).get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	big_sub.custom_minimum_size.x = clampf(tw + 16.0, 240.0, 640.0)
	_big_t = 4.0 + clampf(sub.length() / 40.0, 0.0, 3.0)  # long lines stay a bit longer
	# a new banner fades in over 0.2 s (see _process); one that replaces a banner still up just changes its words
	if not (big_box.visible and big_box.modulate.a > 0.5):
		_big_age = 0.0
		big_box.modulate.a = 0.0
	big_box.visible = true
	_place_top(big_box, big_box.offset_top)
	if open_panel != "":
		_big_t = minf(_big_t, 0.4)


# ======================================================================== input
func _input(event: InputEvent) -> void:
	# remember whether the player is using the keyboard / a controller or the mouse in menus
	if event is InputEventKey or event is InputEventJoypadButton:
		if event.is_pressed() and not (event is InputEventKey and (event as InputEventKey).echo):
			_kb_nav = true
	elif event is InputEventMouseButton or (event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 2.0):
		_kb_nav = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_help"):
		if open_panel == "help":
			_close_panel()
		else:
			open_help()
		get_viewport().set_input_as_handled()
		return
	# keyboard / controller in a card: arrows or Tab start on the first button
	if open_panel != "" and open_panel != "map" and get_viewport().gui_get_focus_owner() == null:
		for a in ["ui_down", "ui_up", "ui_focus_next", "ui_left", "ui_right"]:
			if event.is_action_pressed(a):
				_focus_first()
				get_viewport().set_input_as_handled()
				return
	if not in_game:
		_menu_input(event)
		return
	if chat_edit.visible:
		if event.is_action_pressed("pause"):
			_close_chat()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("chat") and open_panel == "":
		chat_edit.visible = true
		chat_edit.text = ""
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		chat_edit.grab_focus()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and open_panel in ["", "inventory"] and not build_panel.visible:
		var slot := _slot_of_key(event as InputEventKey)
		if slot >= 0 and slot < Game.backpack_items(Net.my_id()).size():
			Game.request("stash_take", [slot])
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("pause"):
		if open_panel != "":
			_close_panel()
		else:
			open_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("inventory"):
		if open_panel == "inventory":
			_close_panel()
		elif open_panel == "":
			open_inventory()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("radio"):
		if open_panel == "radio":
			_close_panel()
		elif open_panel == "":
			open_radio()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("map"):
		if open_panel == "map":
			_close_panel()
		elif open_panel == "":
			open_map()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and open_panel == "" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not Settings.cl_bot:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Main menu without a mouse: Up/Down walk along the signpost planks, Enter/Space picks one,
## Esc closes the open card (or the Host / Join card).
func _menu_input(event: InputEvent) -> void:
	if not menu.visible or loading.visible:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if open_panel != "":
			_close_panel()
			get_viewport().set_input_as_handled()
		elif host_box.visible or join_box.visible:
			var was := "host" if host_box.visible else "join"
			_menu_show("")
			if get_viewport().gui_get_focus_owner():
				get_viewport().gui_get_focus_owner().release_focus()
			if title_new:   # --- art seat --- the kit menu moves with the normal focus (arrows, pad)
				TitleMenu.focus_row(was)
			elif diorama:
				diorama.nav_to(was)
			get_viewport().set_input_as_handled()
		return
	if open_panel != "" or diorama == null or menu_new:
		return
	if event.is_action_pressed("ui_down"):
		diorama.nav(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_up"):
		diorama.nav(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") and diorama.nav_id() != "":
		diorama.activate()
		get_viewport().set_input_as_handled()
		if host_box.visible or join_box.visible:
			_focus_card.call_deferred(host_box if host_box.visible else join_box)


func _focus_card(box: Control) -> void:
	for n in box.find_children("*", "BaseButton", true, false):
		var b := n as BaseButton
		if b.is_visible_in_tree() and not b.disabled:
			b.grab_focus()
			return


func _close_panel() -> void:
	if open_panel != "":
		UIJuice.sfx_close()
	if open_panel in ["settings", "radio"]:
		Settings.save_settings()  # Esc counts as "Done" - never lose a changed setting
	for c in panel_root.get_children():
		if c is Control and open_panel != "" and is_inside_tree() and not c.is_queued_for_deletion():
			_fade_away(c as Control)
		else:
			c.queue_free()
	open_panel = ""
	hud.visible = in_game
	if not in_game:
		_set_menu_cards(true)
	if in_game and not Settings.cl_bot:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## A closing card fades out quickly instead of vanishing. It can no longer be clicked or focused.
func _fade_away(c: Control) -> void:
	c.reparent(fade_root)
	c.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	c.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	var tw := c.create_tween()
	tw.tween_property(c, "modulate:a", 0.0, 0.12)
	tw.tween_callback(c.queue_free)


func _open(id: String, min_size: Vector2 = Vector2(560, 0)) -> VBoxContainer:
	var fresh := open_panel != id
	var swap := open_panel != ""  # one card replaces another: the world stays dimmed, only the paper changes
	for c in panel_root.get_children():
		if fresh and swap and c is CenterContainer and is_inside_tree() and not c.is_queued_for_deletion():
			_fade_away(c as Control)  # the old paper fades out while the new one fades in
		else:
			c.queue_free()
	if open_panel == "settings" and id != "settings":
		Settings.save_settings()
	open_panel = id
	# the two big cards (map, make your rancher) would sit on the corner cards: those step aside
	hud.visible = in_game and not (id in ["map", "creator"])
	_set_menu_cards(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_big_t = minf(_big_t, 0.4)  # a card opening fades the big banner away
	var dim := ColorRect.new()
	dim.color = Color(0.11, 0.07, 0.04, 0.42)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.z_index = 1  # the card itself is drawn above toast notes; the notes stay above the dimmed world
	panel_root.add_child(center)
	var pc := PanelContainer.new()
	pc.custom_minimum_size = min_size
	center.add_child(pc)
	card_pc = pc
	# the last button row is pinned under the scrolling part, so Close / Done is never below the fold
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	pc.add_child(outer)
	# long cards (car dealer, credits, help...) scroll instead of running off the screen
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	outer.add_child(sc)
	var foot := VBoxContainer.new()
	foot.visible = false
	outer.add_child(foot)
	var gap := MarginContainer.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.add_theme_constant_override("margin_right", 0)
	sc.add_child(gap)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.add_child(v)
	var fit := func() -> void:
		if not is_instance_valid(v) or not is_instance_valid(sc):
			return
		var room := (panel_root.size.y if panel_root.size.y > 100.0 else 900.0) - 92.0
		for o in outer.get_children():  # what is pinned above and under the scrolling part
			if o != sc and (o as Control).visible:
				room -= (o as Control).get_combined_minimum_size().y + 10.0
		var need := v.get_combined_minimum_size().y
		sc.custom_minimum_size.y = minf(need, room)
		gap.add_theme_constant_override("margin_right", 16 if need > room else 0)
	var pin := func() -> void:
		if not is_instance_valid(v) or not is_instance_valid(foot):
			return
		var last: Node = v.get_child(v.get_child_count() - 1) if v.get_child_count() > 1 else null
		var is_row := last is Button
		if last is HBoxContainer and last.get_child_count() > 0:
			is_row = true
			for c in last.get_children():
				if not (c is Button):
					is_row = false
		if is_row:
			v.remove_child(last)
			foot.add_child(last)
			foot.visible = true
		fit.call()
	v.minimum_size_changed.connect(fit)
	pin.call_deferred()
	_wire_rows.call_deferred(v, foot)
	if fresh:
		if not swap:
			dim.modulate.a = 0.0
			dim.create_tween().tween_property(dim, "modulate:a", 1.0, 0.2)
		UIJuice.pop_in(pc)
		UIJuice.sfx_open()
		_pop_rows.call_deferred(v)
	if _kb_nav:
		_focus_first.call_deferred()
	return v


## The main-menu cards (name note, Host / Join) hide while a card is open; the 3D signpost stays.
func _set_menu_cards(on: bool) -> void:
	if menu_panel == null:
		return
	if not on:
		if host_box.visible or join_box.visible:
			_menu_show("")
	menu_panel.visible = on
	menu_side.visible = on


## Keyboard / controller: Down from a full-width button goes to the LEFT button of a row of
## buttons under it (left to itself the engine picks the right-hand one).
func _wire_rows(v: Control, foot: Control) -> void:
	if not is_instance_valid(v) or not is_instance_valid(foot):
		return
	var above: Button = null
	for row in v.get_children() + foot.get_children():
		if not (row is Control) or not (row as Control).visible:
			continue
		if row is Button:
			above = row as Button
		elif row is HBoxContainer and row.get_child_count() > 1 and row.get_child(0) is Button:
			var left := row.get_child(0) as Button
			if above != null and above.is_inside_tree() and left.is_inside_tree():
				above.focus_neighbor_bottom = above.get_path_to(left)
			above = null
		elif not (row is Label or row is RichTextLabel):
			above = null


## Keyboard / controller: focus the first button of the open card.
func _focus_first() -> void:
	for n in panel_root.find_children("*", "BaseButton", true, false):
		var b := n as BaseButton
		if b.is_visible_in_tree() and not b.disabled and b.focus_mode != Control.FOCUS_NONE:
			b.grab_focus()
			return


func _pop_rows(v: Control) -> void:
	if is_instance_valid(v):
		UIJuice.pop_children(v, 0.028, 0.1)


func _close_chat() -> void:
	chat_edit.release_focus()
	chat_edit.visible = false
	if in_game and open_panel == "" and not Settings.cl_bot:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ======================================================================== ranch radio
func _on_radio_changed() -> void:
	if radio_pill:
		var np := Radio.now_playing()
		radio_pill.visible = np != ""
		if np.length() > 46:
			np = np.substr(0, 45).strip_edges() + "…"  # never runs into the corner cards
		if Radio.mode == "yt":
			radio_pill.text = "♪ %s   (N: listen along)" % np
		else:
			radio_pill.text = "♪ %s   (N)" % np
		_place_top(radio_pill, 14.0)
		UIJuice.wiggle(radio_pill, 0.05)
	if open_panel == "radio" and not (radio_edit != null and is_instance_valid(radio_edit) and radio_edit.has_focus()):
		open_radio()


func _set_radio_volume(x: float) -> void:
	Settings.radio_volume = x
	var rb := AudioServer.get_bus_index("Radio")
	if rb >= 0:
		AudioServer.set_bus_volume_db(rb, linear_to_db(maxf(x * 0.6, 0.0001)))


func open_radio() -> void:
	var v := _open("radio", Vector2(660, 0))
	v.add_child(_title("Ranch Radio", 46))
	var np := _label(("Now playing: " + Radio.now_playing()) if Radio.mode != "off" else "The radio is off.", 22, true)
	if font_bold:
		np.add_theme_font_override("font", font_bold)
	v.add_child(np)
	if Radio.by != "" and Radio.mode != "off":
		v.add_child(_label("(tuned by %s)" % Radio.by, 16))
	v.add_child(_label("Everyone in the ranch hears the same radio, at the same time. Anyone can change it.", 17, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	for m in [["off", "Off", "purple"], ["fm", "Holly Jolly FM", "red"], ["mix", "Host's Mixtape", "blue"]]:
		var mm: String = m[0]
		row.add_child(_candy(_button(String(m[1]), func() -> void: Radio.request("mode", [mm])), "green" if Radio.mode == mm else ""))
	if Radio.mode in ["fm", "mix"]:
		v.add_child(_button("Skip song  >>", func() -> void: Radio.request("skip")))
	v.add_child(_sticker("Host's Mixtape", "blue", -2.0, 22))
	if multiplayer.is_server():
		var n := Radio.scan_songs().size()
		v.add_child(_label("Your songs folder has %d song%s. Copy MP3, OGG or WAV files into it, then pick Host's Mixtape: the game streams them live to everyone." % [n, "" if n == 1 else "s"], 17, true))
		v.add_child(_button("Open my songs folder", func() -> void: Radio.open_songs_folder()))
	else:
		v.add_child(_label("Plays songs from the host's own songs folder, streamed live to you.", 17, true))
	v.add_child(_sticker("YouTube listen-along", "red", 2.0, 22))
	var yh := HBoxContainer.new()
	yh.add_theme_constant_override("separation", 8)
	v.add_child(yh)
	radio_edit = LineEdit.new()
	radio_edit.placeholder_text = "paste a YouTube song or playlist link"
	radio_edit.max_length = 300
	radio_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	yh.add_child(radio_edit)
	var le := radio_edit
	yh.add_child(_candy(_button("Share", func() -> void:
		Radio.request("yt", [le.text])
		le.release_focus()), "green"))
	if Radio.mode == "yt":
		var lb := _candy(_button("Listen along in my browser (in sync)", func() -> void: Radio.open_youtube()), "green")
		lb.add_theme_font_size_override("font_size", 22)
		v.add_child(lb)
	v.add_child(_label("YouTube songs play in the real YouTube player in your web browser, jumped to the same moment as everyone else. The game never downloads anything from YouTube.", 15, true))
	_slider(v, "Radio volume (just me)", 0.0, 1.5, Settings.radio_volume, _set_radio_volume)
	v.add_child(_button("Close (Esc)", func() -> void:
		Settings.save_settings()
		_close_panel()))


func open_map() -> void:
	Settings.tutorial_event("map")
	# --- ui1 seat --- the full-screen map (scripts/ext/playui/map_view.gd, docs/full/ART_UI_PLAN.md 6):
	# drag, zoom, filter chips, search, place cards, pins and routes. map_new = false shows the old card.
	if map_new:
		for c in panel_root.get_children():
			c.queue_free()   # no dim, no card: the map takes the whole screen (the game runs on behind it)
		if open_panel == "settings":
			Settings.save_settings()
		open_panel = "map"
		hud.visible = false
		_set_menu_cards(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_big_t = minf(_big_t, 0.4)
		UIJuice.sfx_open()
		panel_root.add_child(MapViewScreen.new())
		return
	var v := _open("map", Vector2(0, 0))
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 18)
	v.add_child(th)
	th.add_child(_title("Map of the valley", 36))
	var hint := _label("Mouse wheel or + / -: zoom   ·   M or Esc: close", 16)
	hint.add_theme_color_override("font_color", DIM)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	th.add_child(hint)
	var ms := MapScreen.new()
	var side := (panel_root.size.y if panel_root.size.y > 100.0 else 900.0) - 214.0
	ms.custom_minimum_size = Vector2(side, side)
	v.add_child(ms)
	var lg := HBoxContainer.new()
	lg.add_theme_constant_override("separation", 18)
	v.add_child(lg)
	for it in [["You", MapScreen.ME_COL], ["Friends", MapScreen.FRIEND_COL], ["Job target", Color("#f2b33d")], ["Your ranch", MapScreen.KIND_COL.home], ["Christmas", MapScreen.KIND_COL.xmas], ["Shops", MapScreen.KIND_COL.shop], ["Fun", MapScreen.KIND_COL.fun]]:
		var dot := _label("●", 18)
		dot.add_theme_color_override("font_color", it[1])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		row.add_child(dot)
		row.add_child(_label(String(it[0]), 15))
		lg.add_child(row)


# --- art seat --- the pause menu on the new kit (scripts/ui/ui_kit.gd; docs/full/ART_UI_PLAN.md 5.3).
# pause_new = false shows the card as it was (kept for the before / after pictures).
const UiKit := preload("res://scripts/ui/ui_kit.gd")
const MapViewScreen := preload("res://scripts/ext/playui/map_view.gd")   # --- ui1 seat ---
var map_new := true   # --- ui1 seat --- false = the old map card (for before / after pictures)
const TitleMenu := preload("res://scripts/ui/screens/title_menu.gd")   # --- art seat --- the title screen on the kit
var pause_new := true
var menu_new := true   # --- art seat --- false = the old signpost title screen (for before / after pictures)
var title_new := false   # the owner liked the signpost title screen better (2026-11-11 17:30): the kit title (TitleMenu) only when true


func open_pause() -> void:
	if not pause_new:
		_open_pause_old()
		return
	var v := _open("pause", Vector2(UiKit.px(940), 0))
	if card_pc:
		card_pc.add_theme_stylebox_override("panel", UiKit.panel_box())
	v.add_theme_constant_override("separation", UiKit.px(14))
	var head := HBoxContainer.new()
	v.add_child(head)
	var tt := UiKit.title("Paused")
	tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tt)
	var esc := HBoxContainer.new()
	esc.add_theme_constant_override("separation", UiKit.px(8))
	esc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	esc.add_child(UiKit.key("Esc"))
	esc.add_child(UiKit.label("back to the game", UiKit.T_SMALL, UiKit.INK2))
	head.add_child(esc)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", UiKit.px(28))
	v.add_child(cols)
	# left: what you can do, most wanted first; ONE gold button
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(UiKit.px(340), 0)
	left.add_theme_constant_override("separation", UiKit.px(8))
	cols.add_child(left)
	var resume := UiKit.button("Resume", _close_panel, "primary")
	left.add_child(resume)
	left.add_child(UiKit.button("Settings", open_settings))
	left.add_child(UiKit.button("Character and outfit", func() -> void: open_creator(true)))
	left.add_child(UiKit.button_key("Map", "M", open_map))
	left.add_child(UiKit.button_key("Ranch Radio", "N", open_radio))
	left.add_child(UiKit.button_key("How to play", "F1", open_help))
	# --- admin seat --- the owner's panel also opens from here (only shown to the admin host)
	if AdminExt.is_admin():
		left.add_child(UiKit.button_key("Ranch Office (owner)", "F10", func() -> void:
			_close_panel()
			var ap := get_tree().root.find_child("AdminPanel", true, false)
			if ap and ap.has_method("open"):
				ap.call("open")))
	# --- end admin seat ---
	left.add_child(UiKit.gap(2))
	left.add_child(UiKit.rule())
	var unstick := func() -> void:
		var p := get_tree().get_first_node_in_group("local_player") as Player
		if p:
			p.unstuck()
		_close_panel()
	left.add_child(UiKit.button("I'm stuck - take me back to the ranch", unstick, "quiet"))
	if Settings.tutorial_text() != "":
		var hide_tips := func() -> void:
			Settings.skip_tutorial()
			_close_panel()
		left.add_child(UiKit.button("Hide the getting-started tips", hide_tips, "quiet"))
	left.add_child(UiKit.button("Credits", open_credits, "quiet"))
	# right: the ranch card - where things stand, who is here, how friends join
	var card := UiKit.card()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", UiKit.px(6))
	card.add_child(cv)
	cv.add_child(UiKit.section("The ranch"))
	cv.add_child(UiKit.pair("Today", clock_label.text if clock_label else ""))
	cv.add_child(UiKit.pair("Money", money_label.text if money_label else "", UiKit.GOLD_DARK))
	if rank_label and rank_label.text != "":
		cv.add_child(UiKit.pair("Standing", rank_label.text))
	if Game.loan > 0 and loan_label:
		cv.add_child(UiKit.pair("Bank", loan_label.text))
	cv.add_child(UiKit.gap(4))
	cv.add_child(UiKit.rule())
	cv.add_child(UiKit.section("Who is here"))
	var ids: Array = Net.players.keys()
	ids.sort()
	for id in ids:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UiKit.px(8))
		var dot := UiKit.label("●", UiKit.T_SMALL, UiKit.GOLD if int(id) == multiplayer.get_unique_id() else UiKit.INK2)
		row.add_child(dot)
		row.add_child(UiKit.label(String(Net.players[id].name), UiKit.T_BODY))
		if int(id) == 1:
			row.add_child(UiKit.label("host", UiKit.T_SMALL, UiKit.INK2))
		cv.add_child(row)
	if ids.is_empty():
		cv.add_child(UiKit.label("Just you.", UiKit.T_SMALL, UiKit.INK2))
	cv.add_child(UiKit.label("The game keeps running for your friends while this is open.", UiKit.T_TINY, UiKit.INK2))
	cv.add_child(UiKit.gap(4))
	cv.add_child(UiKit.rule())
	cv.add_child(UiKit.section("Friends join with"))
	if Steamworks.lobby_id != 0:
		var code := UiKit.label(Steamworks.lobby_code(Steamworks.lobby_id), 44, UiKit.INK, "head")
		cv.add_child(code)
		var hint := UiKit.label("They type this code under Join a friend - or invite them through Steam.", UiKit.T_SMALL, UiKit.INK2)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(hint)
		var inv := UiKit.button("Invite Steam friends", func() -> void: Steamworks.open_invite_overlay())
		inv.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		cv.add_child(inv)
	elif multiplayer.is_server():
		cv.add_child(_address_note(Net.host_address_hint()))
	else:
		cv.add_child(UiKit.label("Ask the host: the code is on their pause menu.", UiKit.T_SMALL, UiKit.INK2))
	if multiplayer.is_server() and CombatExt.ON:
		# host rule from the combat seat: may friends punch each other over (R)?
		var kb := CheckBox.new()
		kb.text = "Friendly knock-overs (R punches a friend over)"
		kb.button_pressed = CombatExt.pvp
		kb.focus_mode = Control.FOCUS_ALL
		kb.add_theme_font_size_override("font_size", UiKit.px(UiKit.T_SMALL))
		kb.add_theme_color_override("font_color", UiKit.INK)
		kb.toggled.connect(func(on: bool) -> void: Game.request("combat_pvp", [1 if on else 0]))
		cv.add_child(kb)
	# foot: leaving, quiet and to the right; saving for the host
	v.add_child(UiKit.rule())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", UiKit.px(10))
	v.add_child(foot)
	if multiplayer.is_server():
		foot.add_child(UiKit.button("Save the ranch now", func() -> void:
			toast("Ranch saved." if Game.save_game() else "Couldn't save the ranch! Check that the disk isn't full.")))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)
	foot.add_child(UiKit.button("Leave to main menu", func() -> void: _main().end_session()))
	var quit_game := func() -> void:
		if multiplayer.is_server():
			Game.save_game()
		get_tree().quit()
	foot.add_child(UiKit.button("Quit game", quit_game, "quiet"))
	resume.grab_focus.call_deferred()


func _open_pause_old() -> void:
	var v := _open("pause", Vector2(600, 0))
	v.add_child(_title("Paused", 40))
	var pl := _label("The game keeps running for your friends.", 16)
	pl.add_theme_color_override("font_color", DIM)
	v.add_child(pl)
	# rank and bank loan moved here from the play screen
	var standing := rank_label.text
	if Game.loan > 0:
		standing += "\n" + loan_label.text
	if standing != "":
		v.add_child(_label(standing, 17, true))
	if Steamworks.lobby_id != 0:
		var code := _label("Code for friends:  %s" % Steamworks.lobby_code(Steamworks.lobby_id), 24)
		if font_bold:
			code.add_theme_font_override("font", font_bold)
		v.add_child(code)
		var ch := _label("Friends type it under Join a friend. Or invite them through Steam:", 16, true)
		ch.add_theme_color_override("font_color", DIM)
		v.add_child(ch)
		v.add_child(_button("Invite Steam friends", func() -> void: Steamworks.open_invite_overlay()))
	elif multiplayer.is_server():
		v.add_child(_address_note(Net.host_address_hint()))
	v.add_child(_button("Resume", _close_panel))
	v.add_child(_pair(_button("Character / outfit", func() -> void: open_creator(true)), _button("Settings", open_settings)))
	v.add_child(_pair(_button("Map (M)", open_map), _button("Ranch Radio (N)", open_radio)))
	v.add_child(_pair(_button("How to play (F1)", open_help), _button("Credits", open_credits)))
	if StoryExt.ON:   # --- story seat ---
		v.add_child(_pair(_button("Journal (J)", func() -> void: StoryExt.open_journal()), _button("Story: replay the last talk", func() -> void:
			_close_panel()
			StoryExt.replay_talk())))
	if Settings.tutorial_text() != "":
		v.add_child(_button("Hide the getting-started tips", func() -> void:
			Settings.skip_tutorial()
			_close_panel()))
	v.add_child(_button("I'm stuck! Take me back to the ranch", func() -> void:
		var p := get_tree().get_first_node_in_group("local_player") as Player
		if p:
			p.unstuck()
		_close_panel()))
	if multiplayer.is_server() and CombatExt.ON:
		# host rule from the combat seat: may friends punch each other over (R)?
		var kb := CheckBox.new()
		kb.text = "Friendly knock-overs (R punches a friend over)"
		kb.button_pressed = CombatExt.pvp
		kb.focus_mode = Control.FOCUS_ALL
		kb.toggled.connect(func(on: bool) -> void: Game.request("combat_pvp", [1 if on else 0]))
		v.add_child(kb)
	if multiplayer.is_server() and HuntExt.ON:
		# --- hunt seat --- host rule: wolves and wild dogs watch and follow but never lunge
		var pw := CheckBox.new()
		pw.text = "Peaceful wildlife (wolves and wild dogs only watch)"
		pw.button_pressed = HuntExt.peace
		pw.focus_mode = Control.FOCUS_ALL
		pw.toggled.connect(func(on: bool) -> void: Game.request("hunt_peace", [1 if on else 0]))
		v.add_child(pw)
	if multiplayer.is_server():
		v.add_child(_button("Save the ranch now", func() -> void:
			toast("Ranch saved." if Game.save_game() else "Couldn't save the ranch! Check that the disk isn't full.")))
	var leave_txt := "Leave to main menu"
	v.add_child(_pair(_button(leave_txt, func() -> void: _main().end_session()), _button("Quit game", func() -> void:
		if multiplayer.is_server():
			Game.save_game()
		get_tree().quit())))


## Two buttons side by side, same width.
func _pair(a: Control, b: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	for c in [a, b]:
		(c as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(c as Control).size_flags_stretch_ratio = 1.0
		h.add_child(c)
	return h


## The host's "friends join at this address" note on the pause card: a quiet inset box with the
## address in big letters, easy to read out loud. The words come from Net.host_address_hint().
func _address_note(hint: String) -> Control:
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER2
	sb.border_color = Color(INK, 0.3)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 12
	box.add_theme_stylebox_override("panel", sb)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 2)
	box.add_child(bv)
	bv.add_child(_sticker("How friends join"))
	for line in hint.split("\n", false):
		var at := line.find(" join: ")
		var what := _label((line if at < 0 else line.substr(0, at + 6)).strip_edges(), 15, true)
		what.add_theme_color_override("font_color", DIM)
		bv.add_child(what)
		if at < 0:
			continue
		var addr := _label(line.substr(at + 7).strip_edges(), 24, true)
		if font_bold:
			addr.add_theme_font_override("font", font_bold)
		bv.add_child(addr)
	return box


func open_help() -> void:
	if menu_new:   # --- art seat --- three tabs on the kit, no scrolling at 1280x720
		(load("res://scripts/ui/screens/help_card.gd") as GDScript).call("build", self)
		return
	var v := _open("help", Vector2(1120, 0))
	v.add_child(_title("How to play", 40))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 28)
	v.add_child(h)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.9
	h.add_child(left)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(right)
	for sec in HELP_LEFT:
		left.add_child(_sticker(String(sec[0])))
		var r := _rich(16)
		r.text = String(sec[1])
		left.add_child(r)
	for sec in HELP_RIGHT:
		right.add_child(_sticker(String(sec[0])))
		var r2 := _rich(16)
		r2.text = String(sec[1])
		right.add_child(r2)
	v.add_child(_button("Close (F1 or Esc)", _close_panel))


const HELP_LEFT := [
	["On foot", "[b]WASD[/b] walk · [b]Mouse[/b] look · [b]Shift[/b] run · [b]Space[/b] jump
[b]E[/b] use, talk, pick up, get in a car · [b]V[/b] first / third person
[b]Left mouse[/b] snowball (hold longer = knock-down), or eat a bite
[b]Right mouse[/b] shove · [b]R[/b] punch (if the host allows it) · [b]F[/b] flop over
[b]G[/b] wave · [b]B[/b] dance · [b]K[/b] cheer · [b]Q[/b] the wheel · [b]X[/b] drop
[b]Z[/b] into the backpack · [b]1[/b]-[b]6[/b] take a pocket out · [b]I[/b] inventory
Hold [b]G[/b] on a friend: trade · gear, food, seeds and tools: hold [b]Q[/b] (the wheel)
Gun: [b]Right mouse[/b] aim · [b]Left[/b] fire · [b]R[/b] reload · Wild land: hold [b]E[/b]"],
	["In a car", "[b]W / S[/b] gas, brake and reverse · [b]A / D[/b] steer
[b]Space[/b] handbrake (drift!) · [b]R[/b] flip back over · [b]H[/b] horn
[b]W + S[/b] = burnout (let go of S to launch) · [b]L[/b] lights · [b]E[/b] get out
[b]V[/b] view from the seat (the mouse looks around inside)"],
	["Screens", "[b]J[/b] journal (story, chores, notes, how-to) · [b]H[/b] what now?
[b]M[/b] map · [b]N[/b] Ranch Radio · [b]T[/b] build menu
[b]Tab[/b] (hold) who's here · [b]Enter[/b] text chat
Hold [b]C[/b] to talk (people near you hear you)
[b]Esc[/b] pause menu · [b]F1[/b] this page"],
	["Holiday jobs (J shows the list)", "[b]Tree Rush[/b]: Mayor Mabel, town square
[b]Gift Run[/b]: Postmaster Pip, post office
[b]Christmas Feast[/b]: Chef Juniper, Jingle Diner
[b]Snowy Sprint[/b]: Coach Comet, by the loop road
[b]Light It Up[/b]: press [b]T[/b] and put up lights at the ranch"],
]

const HELP_RIGHT := [
	["Farming", "On the brown field squares: [b]E[/b] to till, plant (the seed: hold [b]Q[/b], Seeds), water and harvest."],
	["Animals", "Buy them at Bramble Livestock Market: they wait in the yard outside. Take birds home in a poultry crate ([b]E[/b] at the yard, load the crate on a pickup) or have them delivered next morning. Each kind lives in a house you build ([b]T[/b], Structures). Fill the feed and the water trough once a day: hens lay eggs (collect them at the nest box), cows and goats give milk, sheep grow wool. Animals never die: without feed or water they only stop giving. Look at an animal for its card; [b]K[/b] marks a keeper."],   # --- farm seat ---
	["Building", "[b]T[/b] opens the build menu on your ranch. Pieces snap together: a floor first, walls on its edges, a roof on top. A green ghost is fine, a red one says why in the bar below. Ranch buildings are marked out first: then friends bring wood and stone and hammer them up ([b]E[/b]). Wood and stone come from Nailed It Hardware."],   # --- build seat ---
	["Shopping and selling", "Shops hand you crates: carry them to a vehicle ([b]E[/b]), drive home and unload at the barn. In walk-in stores, take things off the shelves ([b]E[/b]) and pay at the till: leaving without paying is shoplifting! To sell, pack crates at the barn and drive them to a store that buys them, or use your Ranch Stand (60%). New stock comes every morning at 4:00."],
	["Backpacks", "Buy one at Cozy Threads. [b]Z[/b] puts what you hold in the backpack. [b]1[/b] to [b]6[/b] take that pocket's thing out again (what you hold swaps in). [b]I[/b] shows everything you have, sorted into tabs."],
	["Ice fishing", "Stand at a hole on Frosty Pond and press [b]E[/b]. When it says A BITE!, press [b]E[/b] fast, then tap [b]E[/b] to keep the needle in the green until the bar fills."],
	["Heists and the Sheriff", "Green delivery trucks carry the stores' stock: stop one and grab a crate from the back doors. If someone sees you steal, police cars come after you. Get far away to lose them, or the ranch pays a fine."],
	["Day and night", "Eat when your Food bar runs low and sleep in a camp bed at the ranch house. When everyone is in bed, it's morning and the ranch is saved."],
]


# ======================================================================== shops
func open_shop(shop_id: String) -> void:
	if not Defs.SHOPS.has(shop_id):
		return
	var shop: Dictionary = Defs.SHOPS[shop_id]
	if shop.get("creator", false):
		open_creator(true)
		return
	var v := _open("shop:" + shop_id, Vector2(620, 0))
	var skinned := BizSkin.has(shop_id)
	if skinned:
		BizSkin.header(self, shop_id, v, String(shop.name))
	else:
		v.add_child(_title(shop.name, 40))
	if not shop.get("gas", false) and not (menu_new and shop.get("bank", false)):   # --- art seat --- the bank shows it in its statement
		v.add_child(_label("Ranch wallet: %s" % Defs.money(Game.wallet), 20))
	if shop.has("soon"):
		v.add_child(_label(str(shop.soon), 20, true))
	if shop.has("tip"):
		v.add_child(_label(str(shop.tip), 17, true))
	if shop.get("gas", false):
		# a pump display: dark glass, big green digits
		var disp := PanelContainer.new()
		var ds := StyleBoxFlat.new()
		ds.bg_color = Color("#1d2a31")
		ds.border_color = Color("#3d5566")
		ds.set_border_width_all(3)
		ds.set_corner_radius_all(8)
		ds.content_margin_left = 18
		ds.content_margin_right = 18
		ds.content_margin_top = 10
		ds.content_margin_bottom = 12
		disp.add_theme_stylebox_override("panel", ds)
		v.add_child(disp)
		var dg := GridContainer.new()
		dg.columns = 2
		dg.add_theme_constant_override("h_separation", 24)
		dg.add_theme_constant_override("v_separation", 0)
		disp.add_child(dg)
		for row: Array in [["RANCH WALLET", Defs.money(Game.wallet)], ["FULL TANK", "up to $60.00"]]:
			var k := _label(String(row[0]), 14)
			if font_spaced:
				k.add_theme_font_override("font", font_spaced)
			k.add_theme_color_override("font_color", Color("#7fb8a4"))
			k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dg.add_child(k)
			var d := _label(String(row[1]), 34 if row[0] == "RANCH WALLET" else 22)
			if font_bold:
				d.add_theme_font_override("font", font_bold)
			d.add_theme_color_override("font_color", Color("#9fe0c8"))
			d.add_theme_color_override("font_outline_color", Color("#9fe0c8", 0.25))
			d.add_theme_constant_override("outline_size", 3)
			d.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			dg.add_child(d)
		v.add_child(_label("To fill up, drive to a pump outside, stay in the driver's seat and press E.", 18, true))
	if shop_id == "stand":
		v.add_child(_label("Press E at the stand to sell all the produce stored at the ranch for 60% of its price. Stores in town pay the full price.", 18, true))
		var stored: Array[String] = []
		for b in Defs.SHOPS.stand.get("buys", []):
			var n := int(Game.inventory.get(b, 0))
			if n > 0:
				stored.append("%s ×%d" % [Defs.item_name(String(b)), n])
		v.add_child(_sticker("In the ranch storage now"))
		var sl := _label(", ".join(stored) if not stored.is_empty() else "Nothing to sell yet. Harvest, collect eggs and milk, and put it into the ranch storage first.", 17, true)
		if stored.is_empty():
			sl.add_theme_color_override("font_color", DIM)
		v.add_child(sl)
	if shop.get("clinic", false):
		v.add_child(_label("Feeling sleepy or faint? A quick check-up restores your energy.", 18, true))
		v.add_child(_button("Get a check-up  —  $40", func() -> void: Game.request("clinic"); _reopen_shop(shop_id)))
	if shop.get("garage", false):
		v.add_child(_label("Lost a car in a snowdrift? We tow every parked ranch vehicle back to your ranch.", 18, true))
		v.add_child(_button("Tow all ranch vehicles home  —  $30", func() -> void: Game.request("tow_home"); _reopen_shop(shop_id)))
		# garage upgrades for ranch vehicles parked right here
		v.add_child(_sticker("Upgrades for vehicles parked outside"))
		var gs: Array = MapBuilder.SHOP_SPOTS.garage
		var w0 := get_tree().get_first_node_in_group("world")
		var any_here := false
		for vv in Game.vehicles:
			var car: Node3D = w0.get_vehicle(String(vv.name)) if w0 else null
			if car == null or Vector2(car.global_position.x, car.global_position.z).distance_to(Vector2(gs[0], gs[1])) > 32.0 or String(vv.type) == "sled":
				continue
			any_here = true
			var vn2: String = vv.name
			var vl := _label("%s  (holds %d crates)" % [_vehicle_label(vv), Game._cargo_cap(vn2)], 18)
			if font_bold:
				vl.add_theme_font_override("font", font_bold)
			v.add_child(vl)
			var up: Dictionary = Game.vehicle_upgrades(vn2)
			for part in Defs.UPGRADE_ORDER:
				var lvl := int(up.get(part, 0))
				var levels: Array = Defs.UPGRADES[part].levels
				var pt: String = part
				if lvl >= levels.size():
					var done := _label("   %s: maxed out!" % Defs.UPGRADES[part].name, 16)
					done.add_theme_color_override("font_color", GOOD)
					v.add_child(done)
				else:
					v.add_child(_button("%s: %s  —  %s" % [Defs.UPGRADES[part].name, levels[lvl].label, Defs.money(int(levels[lvl].price))], func() -> void: Game.request("upgrade", [vn2, pt]); _reopen_shop(shop_id)))
		if not any_here:
			var nl2 := _label("Drive one of your ranch vehicles here and park it outside to upgrade it.", 16, true)
			nl2.add_theme_color_override("font_color", DIM)
			v.add_child(nl2)
		v.add_child(_sticker("Paint shop: $50 a repaint"))
		var ph := _label("Pick a colour, then the vehicle to repaint:", 16, true)
		ph.add_theme_color_override("font_color", DIM)
		v.add_child(ph)
		var pick2 := ["#c0392b"]
		v.add_child(_swatches(pick2))
		var paint_grid := GridContainer.new()
		paint_grid.columns = 2
		paint_grid.add_theme_constant_override("h_separation", 10)
		paint_grid.add_theme_constant_override("v_separation", 8)
		v.add_child(paint_grid)
		for vv in Game.vehicles:
			if String(vv.type) == "sled":
				continue  # bare wood, nothing to paint (and the ranch has four of them)
			var vn: String = vv.name
			var rb := _button(_vehicle_label(vv), func() -> void: Game.request("paint", [vn, pick2[0]]); _reopen_shop(shop_id))
			rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			paint_grid.add_child(rb)
	if shop_id == "general":
		var gtabs := HBoxContainer.new()
		gtabs.add_theme_constant_override("separation", 6)
		v.add_child(gtabs)
		for tn in GEN_TABS:
			var gname: String = tn
			gtabs.add_child(_tab_button(gname, _shop_tab.get(shop_id, "Food") == gname, func() -> void:
				_shop_tab[shop_id] = gname
				_reopen_shop(shop_id)))
		if _shop_tab.get(shop_id, "Food") == "Clothes":
			_general_clothes(v)
	if shop.get("sells", []).size() > 0 and not (shop_id == "general" and _shop_tab.get(shop_id, "Food") == "Clothes"):
		var food_shop: bool = Defs.ITEMS[shop.sells[0]].kind == "food"
		if shop_id == "general":
			food_shop = _shop_tab.get(shop_id, "Food") == "Food"
		var how := _label(("Food is handed to you to eat (left mouse = bite)." if food_shop else "Purchases are handed to you: carry them to a vehicle (E), drive home and unload at the ranch storage.") + " New stock is delivered every morning at 4:00.", 15, true)
		how.add_theme_color_override("font_color", DIM)
		v.add_child(how)
	if shop_id == "hardware":
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 6)
		v.add_child(tabs)
		for tn in HW_TABS:
			var tname: String = tn
			tabs.add_child(_tab_button(tname, _shop_tab.get(shop_id, "Fences") == tname, func() -> void:
				_shop_tab[shop_id] = tname
				_reopen_shop(shop_id)))
	var rows: Array = []   # [shop that owns the stock, item]
	for item in shop.get("sells", []):
		rows.append([shop_id, item])
	if shop_id == "general":
		rows = GEN_SHARED + rows   # the everything-store also sells the town's food and feed over its counter
	for row: Array in rows:
		var src: String = row[0]
		var item: String = row[1]
		if not Defs.SHOPS.has(src) or not (Defs.SHOPS[src].get("sells", []) as Array).has(item):
			continue
		var it: Dictionary = Defs.ITEMS[item]
		if shop_id == "hardware" and _hw_tab_of(String(item)) != _shop_tab.get(shop_id, "Fences"):
			continue
		if shop_id == "general" and _gen_tab_of(String(item)) != _shop_tab.get(shop_id, "Food"):
			continue
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		v.add_child(h)
		var left := Game.stock_left(src, item)
		# a row: icon · name (and what is left, small) · price in one right-aligned column · buttons
		var ic := ItemIcon.for_item(String(item), 44.0 if ItemIcon.picture(String(item), 44.0) != null else 30.0)   # --- art seat --- the item's own picture
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ic)
		var nv := VBoxContainer.new()
		nv.add_theme_constant_override("separation", -4)
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nv)
		var l := _label(String(it.name), 19)
		if left == 0:
			l.add_theme_color_override("font_color", DIM)
		nv.add_child(l)
		var lft := _label(("%d left" % left) if left > 0 else "sold out until 4:00", 14)
		lft.add_theme_color_override("font_color", DIM)
		nv.add_child(lft)
		var pr := _label(Defs.money(it.buy), 19)
		if font_bold:
			pr.add_theme_font_override("font", font_bold)
		pr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pr.custom_minimum_size.x = 64
		h.add_child(pr)
		var item_id: String = item
		var b1 := _button("Buy 1", func() -> void: Game.request("buy", [src, item_id, 1]); _reopen_shop(shop_id))
		b1.disabled = left <= 0
		h.add_child(b1)
		if it.kind != "food":
			var b5 := _button("Buy 5", func() -> void: Game.request("buy", [src, item_id, 5]); _reopen_shop(shop_id))
			b5.disabled = left <= 0
			h.add_child(b5)
	if shop.get("animals", []).size() > 0:
		v.add_child(_sticker("Animals"))
		var an_l := _label("Bought animals wait in the market yard outside. Take them home yourself (birds in a poultry crate), or have them delivered at the desk there.", 15, true)   # --- farm seat ---
		an_l.add_theme_color_override("font_color", DIM)
		v.add_child(an_l)
	for a in shop.get("animals", []):
		var ad: Dictionary = Defs.animal(String(a))
		var an: String = a
		var ar := HBoxContainer.new()
		ar.add_theme_constant_override("separation", 10)
		v.add_child(ar)
		var aic := ItemIcon.for_item("animal_" + String({"steer": "bull"}.get(an, an)), 44.0)   # --- art seat --- the animal's own picture
		aic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ar.add_child(aic)
		var anl := _label(_nice(Defs.animal_name(an)).capitalize(), 19)
		anl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ar.add_child(anl)
		var apr := _label(Defs.money(int(ad.buy)), 19)
		if font_bold:
			apr.add_theme_font_override("font", font_bold)
		apr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		apr.custom_minimum_size.x = 64
		ar.add_child(apr)
		var ab := _button("Buy", func() -> void: Game.request("buy_animal", [an]); _reopen_shop(shop_id))
		ab.custom_minimum_size.x = 150
		ar.add_child(ab)
	if shop_id == "livestock" and not Defs.grown_types().is_empty():
		v.add_child(_button("Sell all grown " + Defs.grown_sale_text(), func() -> void: Game.request("sell_grown"); _reopen_shop(shop_id)))
	if shop.get("buys", []).size() > 0 and shop_id != "stand":
		v.add_child(_sticker("We buy"))
		var names: Array = []
		for b in shop.buys:
			names.append(Defs.item_name(b).to_lower())
		v.add_child(_label(", ".join(names), 16, true))
		v.add_child(_button("Sell crates from my vehicle parked outside", func() -> void: Game.request("sell_cargo", [shop_id]); _reopen_shop(shop_id)))
		var held := String(Game.carry.get(Net.my_id(), ""))
		if held.begins_with("goods:") and shop.buys.has(Defs.parse_goods(held)[0]):
			v.add_child(_button("Sell the %s I'm carrying" % Defs.carry_name(held), func() -> void: Game.request("sell_carried", [shop_id]); _reopen_shop(shop_id)))
	if shop.get("vehicles", false):
		_dealer(v, shop_id)
	if shop.get("bank", false) and menu_new:   # --- art seat --- the bank as a statement on the kit
		_bank_statement(v, shop_id)
	elif shop.get("bank", false):
		if Game.loan <= 0:
			v.add_child(_label("Grandpa's ranch loan is paid off. The ranch is all yours!", 20, true))
		else:
			v.add_child(_label("Grandpa's ranch loan: %s left. No interest, no deadline: pay it off whenever you like." % Defs.money(Game.loan), 20, true))
			for amt in [100000, 500000]:
				var a2: int = amt
				var pb := _button("Pay %s" % Defs.money(amt), func() -> void: Game.request("pay_loan", [a2]); _reopen_shop(shop_id))
				pb.disabled = Game.wallet < amt or Game.loan < amt
				v.add_child(pb)
			var pall := _button("Pay as much as I can (%s)" % Defs.money(mini(Game.wallet, Game.loan)), func() -> void: Game.request("pay_loan", [mini(Game.wallet, Game.loan)]); _reopen_shop(shop_id))
			pall.disabled = Game.wallet <= 0
			v.add_child(pall)
	v.add_child(_button("Close (Esc)", _close_panel))
	if skinned:
		BizSkin.finish(self, shop_id, card_pc, v)


## --- art seat --- the bank card: a statement (wallet, loan, how much is paid), a bar, and the payments with
## ONE primary ("pay what I can"). Same requests as before (Game.request("pay_loan", [cents])).
func _bank_statement(v: VBoxContainer, shop_id: String) -> void:
	var st := UiKit.card(18)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", UiKit.px(8))
	st.add_child(sv)
	v.add_child(st)
	sv.add_child(UiKit.label("STATEMENT  -  WINTER %d" % Game.day, UiKit.T_TINY, UiKit.GOLD_DARK, "bold"))
	sv.add_child(UiKit.pair("Ranch wallet", Defs.money(Game.wallet)))
	sv.add_child(UiKit.pair("Grandpa's ranch loan left", Defs.money(Game.loan), UiKit.WARN if Game.loan > 0 else UiKit.GOOD))
	var start := maxi(Defs.FULL_START_DEBT if StartExt.on else Defs.START_LOAN, 1)   # a run-down ranch starts with the $10,000 debt, the old start with $25,000
	var paid := clampf(1.0 - float(Game.loan) / float(start), 0.0, 1.0)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = paid
	bar.custom_minimum_size = Vector2(0, UiKit.px(10))
	bar.add_theme_stylebox_override("background", UiKit.box(UiKit.PAPER3, Color(0, 0, 0, 0), 0, UiKit.px(5)))
	bar.add_theme_stylebox_override("fill", UiKit.box(UiKit.INK, Color(0, 0, 0, 0), 0, UiKit.px(5)))
	sv.add_child(bar)
	sv.add_child(UiKit.label("%d%% paid off" % roundi(paid * 100.0), UiKit.T_SMALL, UiKit.INK2))
	if Game.loan <= 0:
		v.add_child(UiKit.label("The loan is paid off. The ranch is all yours!", UiKit.T_BODY, UiKit.GOOD, "bold"))
		return
	var note := UiKit.label("No interest and no deadline: pay it off whenever you like. Anyone on the ranch can pay from the ranch wallet.", UiKit.T_SMALL, UiKit.INK2)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(note)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiKit.px(10))
	v.add_child(row)
	for amt: int in [100000, 500000]:
		var a2 := amt
		var pb := UiKit.button("Pay %s" % Defs.money(amt), func() -> void: Game.request("pay_loan", [a2]); _reopen_shop(shop_id))
		pb.disabled = Game.wallet < amt or Game.loan < amt
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(pb)
	var can := mini(Game.wallet, Game.loan)
	var pall := UiKit.button("Pay what I can  (%s)" % Defs.money(can), func() -> void: Game.request("pay_loan", [mini(Game.wallet, Game.loan)]); _reopen_shop(shop_id), "primary")
	pall.disabled = can <= 0
	v.add_child(pall)


## "Wooden Sled", or "Wooden Sled 2" when the ranch owns more than one of the same kind.
func _vehicle_label(vv: Dictionary) -> String:
	var t := String(vv.type)
	var nm := String(Defs.VEHICLES.get(t, {}).get("name", t))
	var same := 0
	var mine := 0
	for o in Game.vehicles:
		if String(o.type) == t:
			same += 1
			if String(o.name) == String(vv.name):
				mine = same
	return nm if same <= 1 else "%s %d" % [nm, mine]


## Paint picker: "Factory" + 11 colours; the picked one gets a gold ring and its name.
func _swatches(pick: Array) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	var name_l := _label("", 16)
	name_l.add_theme_color_override("font_color", DIM)
	var chips: Array[Button] = []
	var paint := func() -> void:
		for b in chips:
			var on: bool = String(b.get_meta("col")) == String(pick[0])
			var sb := b.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
			sb.border_color = GOLD if on else Color(INK, 0.55)
			sb.set_border_width_all(4 if on else 2)
			b.add_theme_stylebox_override("normal", sb)
		name_l.text = "  " + String(COLOR_NAMES.get(String(pick[0]), ""))
	for c in ["#ffffff", "#c0392b", "#e67e22", "#f1c40f", "#2e8b57", "#16a085", "#3d6fb6", "#8e44ad", "#e84393", "#ecf0f1", "#34495e", "#6d4c41"]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(32, 32)
		b.focus_mode = Control.FOCUS_ALL
		b.tooltip_text = String(COLOR_NAMES.get(c, c))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(c) if c != "#ffffff" else PAPER2
		sb.set_corner_radius_all(18)
		sb.corner_detail = 10
		sb.border_color = Color(INK, 0.55)
		sb.set_border_width_all(2)
		b.add_theme_stylebox_override("normal", sb)
		var hov := sb.duplicate() as StyleBoxFlat
		hov.border_color = INK
		hov.set_border_width_all(3)
		b.add_theme_stylebox_override("hover", hov)
		b.add_theme_stylebox_override("pressed", hov)
		var foc := sb.duplicate() as StyleBoxFlat
		foc.draw_center = false
		foc.border_color = GOLD
		foc.set_border_width_all(2)
		foc.set_expand_margin_all(3)
		b.add_theme_stylebox_override("focus", foc)
		if c == "#ffffff":
			b.text = "F"
			b.tooltip_text = "Factory paint (the vehicle's own colours)"
			b.add_theme_color_override("font_color", INK)
			b.add_theme_color_override("font_hover_color", INK)
			b.add_theme_font_size_override("font_size", 15)
		b.set_meta("col", c)
		var col: String = c
		b.pressed.connect(func() -> void:
			pick[0] = col
			paint.call())
		chips.append(b)
		box.add_child(b)
	box.add_child(name_l)
	paint.call()
	return box


const DEALER_TABS := {"Cars": ["comet", "zephyr", "woolly", "puddle", "rallycar", "driftcar", "dragcar"],
	"Trucks": ["bramble", "hauler", "flatbed", "snowdrift", "tumbleweed"],
	"Fun": ["gizmo", "frosty", "jamboree", "sled"]}
var _dealer_pick := ""
var _dealer_paint: Array = ["#ffffff"]


## Sleighway Motors: tabs, a turning 3D preview of the picked vehicle with its numbers, and small
## cards to pick from. Locked vehicles are greyed with the ranch rank they need.
func _dealer(v: VBoxContainer, shop_id: String) -> void:
	var tab := String(_shop_tab.get(shop_id, "Cars"))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	v.add_child(tabs)
	for tn in DEALER_TABS:
		var tname: String = tn
		tabs.add_child(_tab_button(tname, tab == tname, func() -> void:
			_shop_tab[shop_id] = tname
			var first := ""
			for id: String in DEALER_TABS[tname]:
				if Defs.VEHICLES.has(id):
					first = id
					break
			_dealer_pick = first
			_reopen_shop(shop_id)))
	var ids: Array[String] = []
	for id: String in DEALER_TABS[tab]:
		if Defs.VEHICLES.has(id):
			ids.append(id)
	for id: String in Defs.VEHICLES:  # anything new that no tab lists yet goes under Fun
		if tab == "Fun" and not (DEALER_TABS.Cars.has(id) or DEALER_TABS.Trucks.has(id) or DEALER_TABS.Fun.has(id)) and not PlanesExt.is_plane(id):   # --- planes seat --- aircraft are not sold at the car lot
			ids.append(id)
	if ids.is_empty():
		return
	if not ids.has(_dealer_pick):
		_dealer_pick = ids[0]
	var vd: Dictionary = Defs.VEHICLES[_dealer_pick]
	var rq: int = int(Defs.RANK_REQ.get(_dealer_pick, 1))
	var locked := Game.rank() < rq and not Game.sandbox
	# preview + numbers
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	v.add_child(top)
	var pv := CarPreview.new()
	pv.custom_minimum_size = Vector2(300, 176)
	pv.path = String(vd.get("model", ""))
	pv.pick = _dealer_paint
	pv.dim = locked
	top.add_child(pv)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 4)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(info)
	var nm := _label(String(vd.name), 22, true)
	if font_bold:
		nm.add_theme_font_override("font", font_bold)
	info.add_child(nm)
	var pr := _label(Defs.money(int(vd.price)) + ("   ·   tippy!" if vd.get("tippy", false) else ""), 19)
	info.add_child(pr)
	for st: Array in [["Speed", float(vd.get("top_speed", 40.0)) / 65.0], ["Grip", float(vd.get("grip", 1.0)) / 1.3],
			["Cargo", float(vd.get("cargo", 1)) / 8.0], ["Seats", float(vd.get("seats", 2)) / 8.0]]:
		var sh := HBoxContainer.new()
		sh.add_theme_constant_override("separation", 8)
		var sl := _label(String(st[0]), 15)
		sl.custom_minimum_size.x = 56
		sl.add_theme_color_override("font_color", DIM)
		sh.add_child(sl)
		var bar := StatBar.new()
		bar.value = clampf(float(st[1]), 0.05, 1.0)
		bar.custom_minimum_size = Vector2(150, 12)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sh.add_child(bar)
		info.add_child(sh)
	var buy := _button(("Needs ranch rank %d" % rq) if locked else "Buy this one  —  %s" % Defs.money(int(vd.price)), func() -> void:
		Game.request("buy_vehicle", [_dealer_pick, _dealer_paint[0]])
		_reopen_shop(shop_id))
	buy.disabled = locked or Game.wallet < int(vd.price)
	if locked:
		buy.tooltip_text = "Earn points by farming, selling and doing holiday jobs to reach ranch rank %d." % rq
	info.add_child(buy)
	v.add_child(_swatches(_dealer_paint))
	# the cards to pick from
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	for id in ids:
		var cd: Dictionary = Defs.VEHICLES[id]
		var r2: int = int(Defs.RANK_REQ.get(id, 1))
		var lk := Game.rank() < r2 and not Game.sandbox
		var vid: String = id
		var cb := _button("%s\n%s" % [String(cd.name), ("rank %d" % r2) if lk else Defs.money(int(cd.price))], func() -> void:
			_dealer_pick = vid
			_reopen_shop(shop_id))
		cb.custom_minimum_size = Vector2(186, 58)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.add_theme_font_size_override("font_size", 15)
		cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if lk:
			cb.modulate = Color(1, 1, 1, 0.55)
		if id == _dealer_pick:
			var on := _flat_box(Color(GOLD, 0.28), 10)
			on.border_color = GOLD
			cb.add_theme_stylebox_override("normal", on)
		grid.add_child(cb)


## A thin stat bar for the car cards (ink rim, accent fill).
class StatBar extends Control:
	var value := 0.5

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(GameUI.INK, 0.10))
		draw_rect(Rect2(0, 0, size.x * value, size.y), Color(GameUI.GOLD, 0.9))
		draw_rect(r, Color(GameUI.INK, 0.55), false, 1.5)


## The turning 3D vehicle on the dealer card: its own little world, so nothing else shows.
class CarPreview extends SubViewportContainer:
	var path := ""
	var pick: Array = ["#ffffff"]
	var dim := false
	var _vp: SubViewport
	var _pivot: Node3D
	var _shown := "-"

	func _ready() -> void:
		stretch = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vp = SubViewport.new()
		_vp.own_world_3d = true
		_vp.transparent_bg = true
		_vp.msaa_3d = Viewport.MSAA_4X
		add_child(_vp)
		var cam := Camera3D.new()
		cam.fov = 34.0
		_vp.add_child(cam)
		cam.position = Vector3(5.6, 2.6, 5.6)
		cam.look_at_from_position(cam.position, Vector3(0, 0.55, 0))
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-50, 35, 0)
		sun.light_energy = 1.1
		_vp.add_child(sun)
		var env := WorldEnvironment.new()
		var e := Environment.new()
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.85, 0.82, 0.78)
		e.ambient_light_energy = 0.9
		e.background_mode = Environment.BG_CLEAR_COLOR
		env.environment = e
		_vp.add_child(env)
		_pivot = Node3D.new()
		_vp.add_child(_pivot)
		if dim:
			modulate = Color(1, 1, 1, 0.5)

	func _process(delta: float) -> void:
		if _pivot == null:
			return
		_pivot.rotation.y += delta * 0.6
		if String(pick[0]) != _shown:
			_shown = String(pick[0])
			for c in _pivot.get_children():
				c.queue_free()
			var m := Toon.model(path)
			if m == null:
				return
			var tint := Color.WHITE if _shown == "#ffffff" else Color.WHITE.lerp(Color(_shown), 0.65)
			Toon.apply(m, 0.0, {}, tint)
			_pivot.add_child(m)
			# sit it on the turntable, centred and scaled to fit
			var box := AABB()
			var first := true
			for mi in Toon._all_meshes(m):
				var mesh_i := mi as MeshInstance3D
				if mesh_i.mesh == null:
					continue
				var bb := (m.global_transform.affine_inverse() * mesh_i.global_transform) * mesh_i.mesh.get_aabb()
				box = bb if first else box.merge(bb)
				first = false
			var span := maxf(box.size.x, maxf(box.size.z, box.size.y * 1.4))
			var k := 3.6 / maxf(span, 0.01)
			m.scale = Vector3.ONE * k
			m.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z) * k


const HW_TABS := ["Materials", "Fences", "Lights", "Decorations", "Animals"]   # --- build seat --- Materials = wood and stone
const GEN_TABS := ["Food", "Supplies", "Decorations", "Clothes"]   # aisles of Holly's General & Seed
## Town stock Holly's sells over its own counter (same stock, price and host-decided buy as the owning shop).
const GEN_SHARED := [["market", "sandwich"], ["market", "soup"], ["market", "gingerbread"], ["market", "cocoa"], ["diner", "pie"], ["livestock", "feed"]]


## The Clothes aisle of the everything-store: a shelf list of looks and the same fitting room
## (outfit picker) that Cozy Threads opens. Clothes are free to try on and stay on your own rancher.
func _general_clothes(v: VBoxContainer) -> void:
	var looks: Array[String] = ["winter_parka", "xmas_sweater", "lumberjack", "cowboy"]
	for id in looks:
		var nm := id.capitalize()
		if OutfitsExt.PRESETS.has(id):
			nm = String((OutfitsExt.PRESETS[id] as Dictionary).get("name", nm))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		v.add_child(h)
		var ic := ItemIcon.make("ranch", 30.0)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ic)
		var l := _label(nm, 19)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var fr := _label("free to try on", 15)
		fr.add_theme_color_override("font_color", DIM)
		fr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(fr)
	var b := _button("Open the fitting room", func() -> void: open_creator(true))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 44
	for st_name in ["normal", "hover", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#fbf3dc") if st_name == "normal" else Color("#f6e7bf")
		sb.border_color = GOLD
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(6)
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		b.add_theme_stylebox_override(st_name, sb)
	v.add_child(b)
	var cl := _label("The same racks and mirror as Cozy Threads, across main street from the Jingle Diner.", 15, true)
	cl.add_theme_color_override("font_color", DIM)
	v.add_child(cl)


## Which aisle of the everything-store an item sits in.
func _gen_tab_of(item: String) -> String:
	var kind := String(Defs.ITEMS[item].kind) if Defs.ITEMS.has(item) else ""
	if kind == "food":
		return "Food"
	if kind == "kit" and not (item in ["kit_fence", "kit_hay_bale"]):
		return "Decorations"
	return "Supplies"
var _shop_tab: Dictionary = {}   # shop id -> open tab


## Which tab of Nailed It Hardware a kit sits on.
func _hw_tab_of(item: String) -> String:
	if item == "wood" or item == "stone":   # --- build seat --- building materials
		return "Materials"
	if item.contains("light") or item.contains("lantern"):
		return "Lights"
	if item.contains("fence"):
		return "Fences"
	if item.contains("coop") or item.contains("trough") or item.contains("hay") or item.contains("pen") or item.contains("barn"):
		return "Animals"
	return "Decorations"


func _reopen_shop(shop_id: String) -> void:
	await get_tree().create_timer(0.25).timeout
	if open_panel == "shop:" + shop_id:
		open_shop(shop_id)


# ======================================================================== character creator
var _creator_app: Dictionary = {}
var _creator_rig: CharacterRig
var _creator_in_game := false
var _creator_cam: Camera3D
var _creator_rows: Dictionary = {}
var _creator_note: Label
var _creator_spin: CreatorSpin

const COLOR_NAMES := {
	"#3d6fb6": "Blue", "#c0392b": "Red", "#2e8b57": "Green", "#f1c40f": "Yellow", "#8e44ad": "Purple",
	"#e67e22": "Orange", "#ecf0f1": "Snow white", "#34495e": "Navy", "#e84393": "Pink", "#16a085": "Teal",
	"#7f8c8d": "Grey", "#6d4c41": "Brown", "#ffffff": "Factory paint",
	"#ffe0c4": "Very light", "#f6c9a2": "Light", "#e3a979": "Medium", "#c68456": "Tan", "#9a6239": "Brown", "#6e4426": "Dark",
}


func open_creator(in_game_mode: bool) -> void:
	_creator_in_game = in_game_mode
	_creator_app = Settings.appearance.duplicate()
	_build_creator()


func _build_creator() -> void:
	var v := _open("creator", Vector2(1000, 0))
	var boutique := OutfitsExt.ON   # the outfit picker has the Cozy Threads boutique look
	if boutique and v.get_parent() and v.get_parent().get_parent() and v.get_parent().get_parent().get_parent():
		var card := v.get_parent().get_parent().get_parent().get_parent() as PanelContainer
		if card:
			Boutique.style_panel(card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	v.add_child(h)
	# preview: the character on a little snowy stage, swaying; drag to turn it
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	h.add_child(pv)
	var svc := SubViewportContainer.new()
	svc.custom_minimum_size = Vector2(380, 500)
	svc.stretch = true
	svc.mouse_default_cursor_shape = Control.CURSOR_DRAG
	var frame := PanelContainer.new()
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Boutique.PLUM if boutique and not Boutique.kit else INK   # --- art seat --- kit: ink frame
	fsb.border_color = Boutique.PLUM if boutique and not Boutique.kit else INK
	fsb.set_border_width_all(2)
	fsb.set_corner_radius_all(6)
	fsb.content_margin_left = 2
	fsb.content_margin_right = 2
	fsb.content_margin_top = 2
	fsb.content_margin_bottom = 2
	frame.add_theme_stylebox_override("panel", fsb)
	pv.add_child(frame)
	frame.add_child(svc)
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = false
	sv.msaa_3d = Viewport.MSAA_4X
	svc.add_child(sv)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#e6d8bd")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#f3e6d0")
	e.ambient_light_energy = 0.75
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = e
	sv.add_child(we)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-0.75, 0.55, 0)
	light.light_color = Color("#fff1dc")
	light.shadow_enabled = true
	sv.add_child(light)
	var stage := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.6
	cm.bottom_radius = 1.7
	cm.height = 0.12
	cm.radial_segments = 40
	stage.mesh = cm
	stage.material_override = Toon.mat(Color("#f4f6fa"), 1.0)
	stage.position.y = -0.06
	sv.add_child(stage)
	_creator_cam = Camera3D.new()
	_creator_cam.fov = 32
	_creator_cam.position = Vector3(0, 1.0, 4.2)
	sv.add_child(_creator_cam)
	_creator_rig = CharacterRig.new()
	sv.add_child(_creator_rig)
	_creator_rig.build(_creator_app)
	_creator_spin = CreatorSpin.new()
	_creator_spin.rig = _creator_rig
	sv.add_child(_creator_spin)
	svc.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseMotion and ((ev as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_creator_spin.yaw += (ev as InputEventMouseMotion).relative.x * 0.012
			_creator_spin.hold = 2.5)
	_frame_creator()
	var dh := _label("Drag the picture to turn your rancher", 15)
	dh.add_theme_color_override("font_color", DIM)
	dh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(dh)
	# options
	var ov := VBoxContainer.new()
	ov.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ov.add_theme_constant_override("separation", 10)
	h.add_child(ov)
	if boutique:
		Boutique.header(ov, "Cozy Threads" if _creator_in_game else "Make your rancher", "Boutique & tailoring  -  dress your rancher" if _creator_in_game else "Pick who you are and what you wear")
	else:
		ov.add_child(_title("Make your rancher", 40))
	_creator_rows.clear()
	if HumanBody.available():
		# cartoon characters: pick who you are (people or animals), then a skin tone and a hat
		var ids: Array = HumanBody.PEOPLE + HumanBody.ANIMALS
		var names: Array = []
		for id in ids:
			names.append(HumanBody.model_name(id))
		_opt_cycle(ov, "Character", "char", ids, names)
		var who := String(_creator_app.get("char", "farmer"))
		var dressing := OutfitsExt.ON and who in HumanBody.PEOPLE
		if dressing:
			_outfit_tabs(ov)
		elif CharacterRig.offers(who, "skin"):
			_opt_cycle(ov, "Skin", "skin", Settings.SKIN_TONES, [], true)
		if CharacterRig.offers(who, "hat") and not dressing:
			_opt_cycle(ov, "Hat", "hat", Settings.HATS, ["Cap", "Cowboy hat", "Beanie", "Santa hat", "Elf hat", "Reindeer antlers", "No hat"])
			_opt_cycle(ov, "Hat color", "hat_color", Settings.CLOTH_COLORS, [], true)
		if CharacterRig.offers(who, "glasses") and not dressing:
			_opt_cycle(ov, "Glasses", "glasses", [false, true], ["No", "Yes"])
	else:
		if CharacterRig.has_v3():
			_opt_cycle(ov, "Body", "body", [0, 1, 2, 3], ["Regular", "Big belly", "Beanpole", "Stocky"])
		else:
			_opt_cycle(ov, "Body", "body", [0, 1], ["Body A", "Body B"])
		_opt_cycle(ov, "Skin", "skin", Settings.SKIN_TONES, [], true)
		_opt_cycle(ov, "Hair", "hair", Settings.HAIR_STYLES, [])
		_opt_cycle(ov, "Hair color", "hair_color", Settings.HAIR_COLORS, [], true)
		_opt_cycle(ov, "Eyes", "eye_color", ["#2b3a8c", "#3b2a1a", "#2e7d32", "#1d1d1d", "#7b4fa0"], [], true)
		if CharacterRig.has_v3():
			_opt_cycle(ov, "Top", "top", Settings.TOPS, ["T-shirt + overalls", "Ugly Christmas sweater", "Tank top + jeans"])
		else:
			_opt_cycle(ov, "Top", "top", ["tee_overalls", "sweater"], ["T-shirt + overalls", "Ugly Christmas sweater"])
		_opt_cycle(ov, "Shirt color", "shirt", Settings.CLOTH_COLORS, [], true)
		_opt_cycle(ov, "Trousers color", "pants", Settings.CLOTH_COLORS, [], true)
		_opt_cycle(ov, "Shoes", "shoes", Settings.CLOTH_COLORS, [], true)
		_opt_cycle(ov, "Hat", "hat", Settings.HATS, ["Cap", "Cowboy hat", "Beanie", "Santa hat", "Elf hat", "Reindeer antlers", "No hat"])
		_opt_cycle(ov, "Hat color", "hat_color", Settings.CLOTH_COLORS, [], true)
		_opt_cycle(ov, "Mustache / beard", "facial", Settings.FACIAL, ["None", "Classic mustache", "Handlebar mustache", "Full beard"])
		_opt_cycle(ov, "Glasses", "glasses", [false, true], ["No", "Yes"])
		_opt_cycle(ov, "Scarf", "scarf", [false, true], ["No", "Yes"])
	_creator_note = _label("", 16, true)
	_creator_note.add_theme_color_override("font_color", DIM)
	ov.add_child(_creator_note)
	_creator_refresh_rows()
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ov.add_child(spacer)
	var foot := _label("Friends see your rancher too. You can change it again any time: at the Cozy Threads mirror or from the pause menu." if _creator_in_game else "Friends see your rancher too. You can change it later in town (Cozy Threads) or from the pause menu.", 15, true)
	foot.add_theme_color_override("font_color", DIM)
	ov.add_child(foot)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 10)
	ov.add_child(bh)
	var rb := _button("Random", func() -> void:
		if OutfitsExt.ON and String(_creator_app.get("char", "")) in HumanBody.PEOPLE:
			# a random outfit for the same rancher
			_creator_app = OutfitsExt.randomize(_creator_app)
			_creator_rig.build(_creator_app)
			_frame_creator()
			_outfit_fill()
			return
		var keep_body: Variant = _creator_app.get("body", 0)
		var keep_frame: Variant = _creator_app.get("frame", "m")
		_creator_app = Settings.random_appearance()
		_creator_app.body = keep_body
		_creator_app.frame = keep_frame
		_build_creator())
	rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(rb)
	if OutfitsExt.ON and String(_creator_app.get("char", "")) in HumanBody.PEOPLE:
		var rs := _button("Reset", func() -> void:
			_creator_app = OutfitsExt.reset(_creator_app)
			_creator_rig.build(_creator_app)
			_frame_creator()
			_outfit_fill())
		rs.tooltip_text = "Back to this rancher's own clothes"
		rs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bh.add_child(rs)
	var cb := _button("Cancel", _close_panel)
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(cb)
	var db := _button("Done", func() -> void:
		Net.update_my_appearance(_creator_app)
		_close_panel()
		if not _creator_in_game:
			show_menu())
	db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	db.size_flags_stretch_ratio = 1.4
	bh.add_child(db)
	if boutique:
		for b in bh.get_children():
			Boutique.tag_button(b as Button, false, b == db)
			(b as Button).add_theme_font_size_override("font_size", 20)


# ------------------------------------------------------------------------ outfits (people)
var _outfit_tab := OutfitsExt.cli_tab()
var _outfit_box: VBoxContainer
var _outfit_tabs_row: HBoxContainer


## Calm journal tabs: Outfits (twelve full looks), Tops, Bottoms, Shoes, Hats, Extras, Colours.
func _outfit_tabs(parent: Control) -> void:
	_outfit_tabs_row = HBoxContainer.new()
	_outfit_tabs_row.add_theme_constant_override("separation", 4)
	parent.add_child(_outfit_tabs_row)
	for t in ["Outfits", "Tops", "Bottoms", "Shoes", "Hats", "Extras", "Colours"]:
		var b := _button(t, func() -> void:
			_outfit_tab = t
			_outfit_fill())
		b.name = "Tab_" + t
		b.custom_minimum_size = Vector2(0, 34)
		Boutique.tab(b, t == _outfit_tab)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_outfit_tabs_row.add_child(b)
	var line := ColorRect.new()
	line.color = Color(INK, 0.35)
	line.custom_minimum_size = Vector2(0, 2)
	parent.add_child(line)
	_outfit_box = VBoxContainer.new()
	_outfit_box.add_theme_constant_override("separation", 8)
	_outfit_box.custom_minimum_size = Vector2(0, 330)
	parent.add_child(_outfit_box)
	_outfit_fill()


func _outfit_fill() -> void:
	if not is_instance_valid(_outfit_box):
		return
	for c in _outfit_box.get_children():
		c.queue_free()
	for b in _outfit_tabs_row.get_children():
		Boutique.tab(b as Button, String(b.name) == "Tab_" + _outfit_tab)
	var who := String(_creator_app.get("char", "farmer"))
	var cols: Array = OutfitsExt.COLORS
	var cnames: Array = OutfitsExt.COLOR_NAMES
	match _outfit_tab:
		"Outfits":
			var g := GridContainer.new()
			g.columns = 3
			g.add_theme_constant_override("h_separation", 6)
			g.add_theme_constant_override("v_separation", 6)
			_outfit_box.add_child(g)
			for id in OutfitsExt.PRESET_ORDER:
				var nm := String(OutfitsExt.PRESETS[id].name)
				var b := _button(nm, func() -> void:
					_creator_app = OutfitsExt.wear_preset(_creator_app, id)
					_creator_rig.build(_creator_app)
					_frame_creator()   # a tall hat must stay inside the picture
					_outfit_fill())
				b.custom_minimum_size = Vector2(170, 40)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				Boutique.tag_button(b, String(_creator_app.get("outfit", "")) == id)
				b.add_theme_font_size_override("font_size", 17)
				g.add_child(b)
			var tip := _label("Pick a full outfit, then change any part in the other tabs.", 15, true)
			tip.add_theme_color_override("font_color", DIM)
			_outfit_box.add_child(tip)
		"Tops":
			_opt_cycle(_outfit_box, "Top", "o_top", [""] + OutfitsExt.DONORS, _names_of(OutfitsExt.TOP_NAMES, [""] + OutfitsExt.DONORS))
			_opt_cycle(_outfit_box, "Pattern", "o_pat", OutfitsExt.PATTERNS, OutfitsExt.PATTERN_NAMES)
		"Bottoms":
			_opt_cycle(_outfit_box, "Trousers", "o_legs", [""] + OutfitsExt.DONORS, _names_of(OutfitsExt.LEGS_NAMES, [""] + OutfitsExt.DONORS))
		"Shoes":
			_opt_cycle(_outfit_box, "Shoes", "o_feet", [""] + OutfitsExt.DONORS, _names_of(OutfitsExt.FEET_NAMES, [""] + OutfitsExt.DONORS))
		"Hats":
			if who in HumanBody.OWN_HEADGEAR:
				var n := _label("This character always wears their own hat or helmet.", 16, true)
				n.add_theme_color_override("font_color", DIM)
				_outfit_box.add_child(n)
			else:
				var hats: Array = []
				hats.append_array(Settings.HATS)
				hats.append_array(OutfitsExt.HATS_X)
				_opt_cycle(_outfit_box, "Hat", "hat", hats, _names_of(OutfitsExt.HAT_NAMES, hats))
				_opt_cycle(_outfit_box, "Hat colour", "hat_color", cols.slice(1), cnames.slice(1), true)
		"Extras":
			if CharacterRig.offers(who, "glasses"):
				_opt_cycle(_outfit_box, "Glasses", "glasses", [false, true], ["No", "Yes"])
			_opt_cycle(_outfit_box, "Scarf", "scarf", [false, true], ["No", "Yes"])
			_opt_cycle(_outfit_box, "Mittens", "o_mitts", [false, true], ["No", "Yes"])
			_opt_cycle(_outfit_box, "Apron", "o_apron", [false, true], ["No", "Yes"])
			_opt_cycle(_outfit_box, "Backpack", "o_pack", [false, true], ["No", "Yes"])
		"Colours":
			_opt_cycle(_outfit_box, "Skin", "skin", Settings.SKIN_TONES, [], true)
			_opt_cycle(_outfit_box, "Top", "o_top_c", cols, cnames, true)
			_opt_cycle(_outfit_box, "Top, 2nd", "o_top_c2", cols, cnames, true)
			_opt_cycle(_outfit_box, "Pattern", "o_pat_c", cols, cnames, true)
			_opt_cycle(_outfit_box, "Trousers", "o_legs_c", cols, cnames, true)
			_opt_cycle(_outfit_box, "Shoes", "o_feet_c", cols, cnames, true)
			_opt_cycle(_outfit_box, "Scarf, mittens", "o_x_c", cols, cnames, true)
			_opt_cycle(_outfit_box, "Apron, pack", "o_x_c2", cols, cnames, true)


func _names_of(table: Dictionary, ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		out.append(String(table.get(id, str(id).capitalize())))
	return out


## Rows that don't apply to the picked character hide (animals: no skin tone / glasses;
## characters that already wear a hat or helmet: no hat choice).
func _creator_refresh_rows() -> void:
	if not HumanBody.available():
		return
	var cid := String(_creator_app.get("char", ""))
	var animal := cid in HumanBody.ANIMALS
	var own_hat := cid in HumanBody.OWN_HEADGEAR
	for k in ["skin", "glasses"]:
		if _creator_rows.has(k):
			(_creator_rows[k] as Control).visible = not animal
	for k in ["hat", "hat_color"]:
		if _creator_rows.has(k):
			(_creator_rows[k] as Control).visible = not own_hat
	var notes: Array[String] = []
	if animal:
		notes.append("Animals keep their own fur and don't wear glasses.")
	if own_hat:
		notes.append("This character always wears their own hat or helmet.")
	_creator_note.text = " ".join(notes)
	_creator_note.visible = not notes.is_empty()


## Points the preview camera so the whole character fits (tall people and long horses alike).
func _frame_creator() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(_creator_rig) or not is_instance_valid(_creator_cam):
		return
	var keep := _creator_rig.rotation.y
	_creator_rig.rotation.y = 0.0
	var box := AABB()
	var first := true
	for n in _creator_rig.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	_creator_rig.rotation.y = keep
	if first or box.size.y < 0.05:
		return
	var hh := box.size.y * 0.5 * 1.12
	var half_w := maxf(box.size.x, box.size.z) * 0.5 * 1.08
	var tv := tan(deg_to_rad(_creator_cam.fov * 0.5))
	var aspect := 380.0 / 500.0
	var d := maxf(hh / tv, half_w / (tv * aspect))
	var c := box.get_center()
	_creator_cam.position = Vector3(c.x, c.y + box.size.y * 0.06, c.z + d + maxf(box.size.z * 0.5, 0.2))
	_creator_cam.look_at(c)


## Gently sways the preview character toward the camera (drag to turn it) and keeps it idling.
class CreatorSpin extends Node:
	var rig: CharacterRig
	var yaw := 0.0
	var hold := 0.0
	var _t := 0.0

	func _process(delta: float) -> void:
		if rig == null or not is_instance_valid(rig):
			return
		_t += delta
		if hold > 0.0:
			hold -= delta
		else:
			yaw += delta * 0.45   # turns slowly all the way round; drag to turn it yourself
		rig.rotation.y = yaw
		rig.animate(delta, Vector3.ZERO, true, "walk")


func _opt_cycle(parent: Control, label: String, key: String, values: Array, names: Array, is_color: bool = false) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	parent.add_child(h)
	_creator_rows[key] = h
	var l := _label(label, 19)
	l.custom_minimum_size.x = 150
	h.add_child(l)
	var cur: Variant = _creator_app.get(key, values[0])
	var idx := maxi(0, values.find(cur))
	var shown := Label.new()
	shown.custom_minimum_size = Vector2(250, 34)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	shown.add_theme_font_size_override("font_size", 19)
	if font_bold:
		shown.add_theme_font_override("font", font_bold)
	var refresh := func(i: int) -> void:
		if is_color:
			# a rounded colour chip with the colour's name on it
			var col := Color(str(values[i])) if Color.html_is_valid(str(values[i])) else PAPER2
			var sb := StyleBoxFlat.new()
			sb.bg_color = col
			sb.border_color = Color(INK, 0.8)
			sb.set_border_width_all(2)
			sb.set_corner_radius_all(10)
			shown.add_theme_stylebox_override("normal", sb)
			shown.text = str(names[i]) if names.size() > i else String(COLOR_NAMES.get(str(values[i]), ""))
			shown.add_theme_color_override("font_color", INK if col.get_luminance() > 0.5 else CREAM)
			if OutfitsExt.ON:
				# boutique: a round fabric dot beside the name on a plain card
				var plain := StyleBoxFlat.new()
				plain.bg_color = Boutique.CARD2
				plain.border_color = Color(Boutique.PLUM, 0.35)
				plain.set_border_width_all(1)
				plain.set_corner_radius_all(5)
				plain.content_margin_left = 34
				shown.add_theme_stylebox_override("normal", plain)
				shown.add_theme_color_override("font_color", INK)
				shown.set_meta("dot", col if Color.html_is_valid(str(values[i])) else Color(0, 0, 0, 0))
				shown.queue_redraw()
		elif names.size() > i:
			shown.text = str(names[i])
		else:
			shown.text = str(values[i]).capitalize()
	if is_color and OutfitsExt.ON:
		shown.draw.connect(func() -> void:
			var dc: Color = shown.get_meta("dot", Color(0, 0, 0, 0))
			var cc := Vector2(20, shown.size.y * 0.5)
			if dc.a > 0.0:
				shown.draw_circle(cc, 11.0, dc)
				shown.draw_arc(cc, 11.0, 0, TAU, 28, Color(Boutique.PLUM, 0.7), 1.5, true)
				shown.draw_arc(cc, 7.5, 0, TAU, 24, Color(1, 1, 1, 0.35), 1.0, true)   # stitched fabric ring
			else:
				shown.draw_arc(cc, 11.0, 0, TAU, 28, Color(Boutique.PLUM, 0.7), 1.5, true)
				shown.draw_line(cc + Vector2(-7, 7), cc + Vector2(7, -7), Color(Boutique.PLUM, 0.6), 1.5, true))
	refresh.call(idx)
	var state := [idx]
	var change := func(d: int) -> void:
		state[0] = (state[0] + d + values.size()) % values.size()
		_creator_app[key] = values[state[0]]
		if key == "char" and HumanBody.available():
			_build_creator.call_deferred()   # options + framing depend on who you are
			return
		refresh.call(state[0])
		_creator_rig.build(_creator_app)
		if key == "char":
			_creator_refresh_rows()
			_frame_creator()
		elif key == "hat" or key == "o_pack":
			_frame_creator()
	var lb := _button("<", func() -> void: change.call(-1))
	lb.custom_minimum_size.x = 46
	lb.tooltip_text = "Previous"
	h.add_child(lb)
	h.add_child(shown)
	var rb := _button(">", func() -> void: change.call(1))
	rb.custom_minimum_size.x = 46
	rb.tooltip_text = "Next"
	h.add_child(rb)


# ======================================================================== credits
## Credits screen text. A line starting with "## " is a section heading; blank lines split
## paragraphs. To credit a new asset, add its line (CC BY assets need their exact attribution).
const CREDITS_TEXT := """## Big Head Ranch
Full version. Game design by the Big Head Ranch designer. Code, models and shaders built with Claude Code.
Made with Godot Engine 4.7 (MIT license) and GodotSteam 4.24 (MIT license).

## Music (CC BY 4.0)
Music by Kevin MacLeod (incompetech.com):
"Jingle Bells", "Deck the Halls B", "We Wish you a Merry Christmas",
"Nouvelle Noel", "Adeste Fideles Waltz", "Silent Night"
Licensed under Creative Commons: By Attribution 4.0 License
http://creativecommons.org/licenses/by/4.0/

## Sound effects (CC BY 3.0)
"Chicken Sound Effect" by IMadeIt (opengameart.org/content/chicken-sound-effect), CC BY 3.0
"Pig SFX Pack" by Vladislav Krotov "Vinrax" (opengameart.org/users/vinrax), CC BY 3.0
http://creativecommons.org/licenses/by/3.0/

## 3D models (CC BY 3.0)
Pine Tree with Snow by Chris Lee [CC-BY 3.0] (https://creativecommons.org/licenses/by/3.0/) via Poly Pizza (https://poly.pizza/m/3pWKPFASEn-), rescaled
Snowy Trees by Daniel Melchior [CC-BY 3.0] (https://creativecommons.org/licenses/by/3.0/) via Poly Pizza (https://poly.pizza/m/4yANmlVa-5p), rescaled
Tractor by Poly by Google [CC-BY 3.0] (https://creativecommons.org/licenses/by/3.0/) via Poly Pizza (https://poly.pizza/m/eiXGnD1wN5q), rescaled
Wagon by Poly by Google [CC-BY 3.0] (https://creativecommons.org/licenses/by/3.0/) via Poly Pizza (https://poly.pizza/m/9J0ma6qneqK), rescaled

## Thank you (CC0, free for everyone)
Kenney (kenney.nl): Car Kit, Holiday Kit, Nature Kit, City Kits, Food Kit, Impact, Interface and UI sounds, Music Jingles.
Quaternius (quaternius.com): Ultimate Modular Men, Ultimate Animated Animal Pack, Farm Buildings and snowy nature models.
KayKit by Kay Lousberg: Forest Nature, Holiday Bits, City Builder Bits, Medieval Hexagon, Resource Bits, lanterns and fences.
Tiny Treats by Isa Lousberg: Homely House, Pretty Park, Baked Goods.
Sounds (opengameart.org, Wikimedia Commons): Technopeasant, domasx2, GGBotNet, looneybits, rubberduck, Fupi, Spring Spring, The Midnite Wolf, 15HPanska_Ruttner_Jan.

## Fonts
Fredoka, Nunito, Patrick Hand (SIL Open Font License 1.1), Mountains of Christmas (Apache License 2.0).

## Made for this game
Crops, farm props, hand-held items, vehicle kits, the signpost and the logo were made in Blender for this game. No AI-generated art or audio."""


func open_credits() -> void:
	var v := _open("credits", Vector2(900, 0))
	v.add_child(_title("Credits", 44))
	var para: Array[String] = []
	var flush := func() -> void:
		if para.is_empty():
			return
		var l := _label("\n".join(para), 16, true)
		l.custom_minimum_size.x = 840
		v.add_child(l)
		para.clear()
	for line in CREDITS_TEXT.split("\n"):
		if line.begins_with("## "):
			flush.call()
			v.add_child(_sticker(line.trim_prefix("## ")))
		elif line.strip_edges() == "":
			flush.call()
		else:
			para.append(line)
	flush.call()
	v.add_child(_button("Close", _close_panel))


# ======================================================================== settings
func open_settings() -> void:
	var v := _open("settings", Vector2(1060, 0))
	v.add_child(_title("Settings", 40))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 36)
	v.add_child(cols)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	# ---- picture
	left.add_child(_sticker("Picture"))
	var gh := HBoxContainer.new()
	gh.add_theme_constant_override("separation", 8)
	left.add_child(gh)
	for i in 3:
		var lvl := i
		var b := _button(["Low (laptops)", "Medium", "High"][i], func() -> void:
			Settings.graphics_preset = lvl
			Settings.apply_graphics()
			Settings.save_settings()
			open_settings())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if Settings.graphics_preset == i:
			_candy(b, "green")
		gh.add_child(b)
	_slider(left, "Watercolor look", 0.0, 1.5, Settings.fx_strength, func(x: float) -> void: Settings.fx_strength = x; Settings.settings_changed_emit(), _pct)
	_slider(left, "Field of view", 60.0, 100.0, Settings.fov, func(x: float) -> void: Settings.fov = x; Settings.settings_changed_emit(), func(x: float) -> String: return "%d°" % roundi(x))
	var fh := HBoxContainer.new()
	fh.add_theme_constant_override("separation", 24)
	left.add_child(fh)
	var fs := CheckBox.new()
	fs.text = "Fullscreen"
	fs.button_pressed = Settings.fullscreen
	fs.toggled.connect(func(on: bool) -> void: Settings.set_fullscreen(on); Settings.save_settings(); open_settings())
	fh.add_child(fs)
	var vs := CheckBox.new()
	vs.text = "VSync (no tearing)"
	vs.button_pressed = Settings.vsync
	vs.toggled.connect(func(on: bool) -> void: Settings.set_vsync(on); Settings.save_settings())
	fh.add_child(vs)
	var pe := CheckBox.new()
	pe.text = "Paper edge"
	pe.tooltip_text = "A ragged unpainted paper edge around the picture"
	pe.button_pressed = Settings.fx_paper_edge
	pe.toggled.connect(func(on: bool) -> void: Settings.fx_paper_edge = on; Settings.settings_changed_emit(); Settings.save_settings())
	fh.add_child(pe)
	if not Settings.fullscreen:
		var wh := HBoxContainer.new()
		wh.add_theme_constant_override("separation", 10)
		left.add_child(wh)
		var wl := _label("Window size", 18)
		wl.custom_minimum_size.x = 170
		wh.add_child(wl)
		var cur := DisplayServer.window_get_size()
		var wb := _button("%d × %d   ›" % [cur.x, cur.y], func() -> void:
			Settings.next_window_size()
			Settings.save_settings()
			open_settings())
		wb.tooltip_text = "Click for the next window size"
		wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wh.add_child(wb)
	# ---- controls
	left.add_child(_sticker("Controls"))
	_slider(left, "Mouse speed", 0.0005, 0.008, Settings.mouse_sensitivity, func(x: float) -> void: Settings.mouse_sensitivity = x, func(x: float) -> String: return "%.1f" % (x / 0.0025))
	var iy := CheckBox.new()
	iy.text = "Turn the mouse up / down around"
	iy.button_pressed = Settings.invert_y
	iy.toggled.connect(func(on: bool) -> void: Settings.invert_y = on; Settings.save_settings())
	left.add_child(iy)
	var nu := CheckBox.new()   # --- ui1 seat --- the minimap can stay north up instead of turning with you
	nu.text = "Minimap north up"
	nu.button_pressed = Settings.minimap_north_up
	nu.toggled.connect(func(on: bool) -> void: Settings.minimap_north_up = on; Settings.save_settings())
	left.add_child(nu)
	var kh := _label("All the keys are on How to play (F1). Changing keys is not in this test yet.", 15, true)
	kh.add_theme_color_override("font_color", DIM)
	left.add_child(kh)
	# ---- sound
	right.add_child(_sticker("Sound"))
	_slider(right, "Main volume", 0.0, 1.0, Settings.master_volume, func(x: float) -> void:
		Settings.master_volume = x
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(x, 0.0001))), _pct)
	_slider(right, "Music", 0.0, 1.0, Settings.music_volume, func(x: float) -> void:
		Settings.music_volume = x
		var mb := AudioServer.get_bus_index("Music")
		if mb >= 0:
			AudioServer.set_bus_volume_db(mb, linear_to_db(maxf(x * 0.55, 0.0001))), _pct)
	_slider(right, "Sound effects", 0.0, 1.0, Settings.sfx_volume, func(x: float) -> void:
		Settings.sfx_volume = x
		Settings.apply_sfx_volume(), _pct)
	_slider(right, "Ranch radio", 0.0, 1.5, Settings.radio_volume, _set_radio_volume, _pct)
	# ---- voice chat
	right.add_child(_sticker("Voice chat (friends near you)"))
	var vh := HBoxContainer.new()
	vh.add_theme_constant_override("separation", 8)
	right.add_child(vh)
	for i in 3:
		var mode := i
		var vb := _button(["Off", "Hold C to talk", "Always on"][i], func() -> void:
			Settings.voice_mode = mode
			Settings.save_settings()
			Settings.settings_changed_emit()
			open_settings())
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if Settings.voice_mode == i:
			_candy(vb, "green")
		vh.add_child(vb)
	_slider(right, "Voices volume", 0.0, 2.0, Settings.voice_volume, func(x: float) -> void:
		Settings.voice_volume = x
		var vbus := AudioServer.get_bus_index("Voice")
		if vbus >= 0:
			AudioServer.set_bus_volume_db(vbus, linear_to_db(maxf(x, 0.0001)) + 4.0), _pct)
	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 8)
	right.add_child(mh)
	var ml := _label("Microphone", 18)
	ml.custom_minimum_size.x = 170
	mh.add_child(ml)
	var mic_name := Settings.mic_device
	if mic_name.length() > 26:
		mic_name = mic_name.substr(0, 25) + "…"
	var micb := _button(mic_name + "   ›", func() -> void:
		var list := AudioServer.get_input_device_list()
		if list.is_empty():
			return
		var i := list.find(Settings.mic_device)
		Settings.mic_device = list[(i + 1) % list.size()]
		AudioServer.input_device = Settings.mic_device
		Settings.save_settings()
		open_settings())
	micb.tooltip_text = "Click to switch to the next microphone"
	micb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mh.add_child(micb)
	_slider(right, "Mic boost", 0.5, 6.0, Settings.mic_gain, func(x: float) -> void: Settings.mic_gain = x, func(x: float) -> String: return "×%.1f" % x)
	if Settings.voice_mode == 2:
		_slider(right, "Always-on pickup", 0.005, 0.12, 0.125 - Settings.mic_threshold, func(x: float) -> void: Settings.mic_threshold = 0.125 - x, func(x: float) -> String: return "%d%%" % roundi((x - 0.005) / 0.115 * 100.0))
	if StoryExt.ON:   # --- story seat --- one-time hints can be seen again
		var hb := _button("Show hints again", func() -> void:
			Settings.reset_hints()
			Events.toast.emit("Hints will show once more, each when its moment comes."))
		hb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		right.add_child(hb)
	var sv := _label("Changes are saved right away.", 15)
	sv.add_theme_color_override("font_color", DIM)
	v.add_child(sv)
	v.add_child(_button("Done", _close_panel))


func _pct(x: float) -> String:
	return "%d%%" % roundi(x * 100.0)


func _slider(parent: Control, label: String, lo: float, hi: float, val: float, cb: Callable, fmt: Callable = Callable()) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	parent.add_child(h)
	var l := _label(label, 18)
	l.custom_minimum_size.x = 170
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = (hi - lo) / 100.0
	s.value = val
	s.custom_minimum_size.x = 210
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_ALL
	s.value_changed.connect(cb)
	h.add_child(s)
	if fmt.is_valid():
		var vl := _label(fmt.call(val), 17)
		vl.custom_minimum_size.x = 54
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		vl.add_theme_color_override("font_color", DIM)
		h.add_child(vl)
		s.value_changed.connect(func(x: float) -> void: vl.text = fmt.call(x))
