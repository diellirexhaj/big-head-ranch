class_name PlaneHud
extends CanvasLayer
## Slim flying read-out, only while the local player sits in an aircraft: height above the ground and the
## throttle lever next to the game's own speed and fuel (bottom right, plain outlined text like the car
## read-out), one hint line for the pilot (too low, lift off, rim wind, tipped over) and the keys: the first
## flights of a session a paper card with every key while on the ground, folded into a one-line key strip at the
## bottom once the plane is in the air (and on every later flight); F1 in an aircraft opens the full card again.
## Ranch-journal look: cream paper, brown ink, one gold accent.

const INK := Color("#3b2a20")
const PAPER := Color("#f6ecda")
const GOLD := Color("#d9962b")
const CREAM := Color("#fff6e0")
const KEYS := [["W / S", "throttle up / down"], ["S", "throttle shut: brake on the ground, flaps in the air"], ["A / D", "bank and turn  (steer on the ground)"],
	["SPACE", "nose up  -  lift off, climb, round out"], ["SHIFT", "nose down"], ["V", "cockpit view"], ["Mouse", "look around"],
	["R", "put a tipped plane back on its wheels"], ["P", "change seat (on the ground)"], ["E", "get out (on the ground)"]]
const RIDER_KEYS := [["Mouse", "look around"], ["V", "look from your seat"], ["P", "change seat"], ["E", "get out (on the ground)"]]
const STRIP := [["W/S", "throttle"], ["A/D", "bank"], ["SPACE", "nose up"], ["SHIFT", "nose down"], ["V", "cockpit"], ["F1", "all keys"]]
const RIDER_STRIP := [["Mouse", "look"], ["V", "seat view"], ["P", "change seat"], ["F1", "all keys"]]

static var cards_shown := 0     # this session: the key card shows itself for the first flights only
static var force_card := false  # picture tours

var _font: Font
var _hand: Font
var _alt: Label
var _thr: ProgressBar
var _hint: Label
var _hint_box: PanelContainer
var _card: PanelContainer
var _card_t := 0.0
var _strip: PanelContainer
var _full := false            # the full card was asked for with F1: it stays until F1 again
var _plane: Aircraft
var _pilot := false
var _hint_now := ""
var _hint_hold := 0.0
var _root: Control


func _init() -> void:
	layer = 6


func _ready() -> void:
	_font = _load_font("res://assets/fonts/nunito/Nunito-ExtraBold-Static.ttf", "res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf")
	_hand = _load_font("res://assets/fonts/patrickhand/PatrickHand-Regular.ttf", "")
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	# bottom right, above the game's speed and fuel
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	col.grow_vertical = Control.GROW_DIRECTION_BEGIN
	col.offset_right = -28.0
	col.offset_bottom = -118.0
	col.alignment = BoxContainer.ALIGNMENT_END
	col.add_theme_constant_override("separation", 2)
	_root.add_child(col)
	_alt = _text("0 m up", 26)
	_alt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(_alt)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	var tl := _text("Throttle", 16)
	row.add_child(tl)
	_thr = ProgressBar.new()
	_thr.custom_minimum_size = Vector2(150, 10)
	_thr.show_percentage = false
	_thr.max_value = 100.0
	_thr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(INK, 0.55)
	bg.set_corner_radius_all(5)
	var fg := StyleBoxFlat.new()
	fg.bg_color = GOLD
	fg.set_corner_radius_all(5)
	_thr.add_theme_stylebox_override("background", bg)
	_thr.add_theme_stylebox_override("fill", fg)
	row.add_child(_thr)
	# hint: a small paper slip, top centre
	_hint_box = _paper()
	_hint_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_hint_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_box.offset_top = 96.0
	_hint = Label.new()
	_hint.add_theme_font_override("font", _hand if _hand else _font)
	_hint.add_theme_font_size_override("font_size", 26)
	_hint.add_theme_color_override("font_color", INK)
	_hint_box.add_child(_hint)
	_hint_box.visible = false
	_root.add_child(_hint_box)
	visible = false


func _load_font(a: String, b: String) -> Font:
	if ResourceLoader.exists(a):
		return load(a) as Font
	if b != "" and ResourceLoader.exists(b):
		return load(b) as Font
	return null


func _text(t: String, size: int) -> Label:
	var l := Label.new()
	l.text = t
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", CREAM)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", 7)
	return l


func _paper() -> PanelContainer:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER
	sb.border_color = INK
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 10.0
	sb.shadow_color = Color(0, 0, 0, 0.18)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	pc.add_theme_stylebox_override("panel", sb)
	return pc


func _build_card(plane: Aircraft, pilot: bool) -> void:
	if _card:
		_card.queue_free()
	_card = _paper()
	_card.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_card.offset_left = 28.0
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	_card.add_child(v)
	var head := Label.new()
	head.text = ("Flying the %s" if pilot else "Riding in the %s") % String(plane.def.name)
	head.add_theme_font_override("font", _hand if _hand else _font)
	head.add_theme_font_size_override("font_size", 30)
	head.add_theme_color_override("font_color", INK)
	v.add_child(head)
	var rule := ColorRect.new()
	rule.color = GOLD
	rule.custom_minimum_size = Vector2(0, 3)
	v.add_child(rule)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 2)
	v.add_child(grid)
	for k: Array in (KEYS if pilot else RIDER_KEYS):
		var kl := Label.new()
		kl.text = String(k[0])
		if _font:
			kl.add_theme_font_override("font", _font)
		kl.add_theme_font_size_override("font_size", 18)
		kl.add_theme_color_override("font_color", INK)
		grid.add_child(kl)
		var dl := Label.new()
		dl.text = String(k[1])
		dl.add_theme_font_override("font", _hand if _hand else _font)
		dl.add_theme_font_size_override("font_size", 21)
		dl.add_theme_color_override("font_color", Color(INK, 0.85))
		grid.add_child(dl)
	if pilot:
		var tip := Label.new()
		tip.text = "Let go of everything and it flies level by itself."
		tip.add_theme_font_override("font", _hand if _hand else _font)
		tip.add_theme_font_size_override("font_size", 21)
		tip.add_theme_color_override("font_color", Color(INK, 0.85))
		v.add_child(tip)
	_root.add_child(_card)


func _build_strip(pilot: bool) -> void:
	if _strip:
		_strip.queue_free()
	_strip = _paper()
	(_strip.get_theme_stylebox("panel") as StyleBoxFlat).content_margin_top = 4.0
	(_strip.get_theme_stylebox("panel") as StyleBoxFlat).content_margin_bottom = 5.0
	_strip.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_strip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_strip.offset_bottom = -18.0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(row)
	var first := true
	for k: Array in (STRIP if pilot else RIDER_STRIP):
		if not first:
			var dot := Label.new()
			dot.text = " "
			row.add_child(dot)
		first = false
		var kl := Label.new()
		kl.text = String(k[0])
		if _font:
			kl.add_theme_font_override("font", _font)
		kl.add_theme_font_size_override("font_size", 15)
		kl.add_theme_color_override("font_color", GOLD.darkened(0.25) if String(k[0]) == "F1" else INK)
		row.add_child(kl)
		var dl := Label.new()
		dl.text = String(k[1])
		dl.add_theme_font_override("font", _hand if _hand else _font)
		dl.add_theme_font_size_override("font_size", 19)
		dl.add_theme_color_override("font_color", Color(INK, 0.85))
		row.add_child(dl)
	_root.add_child(_strip)


func enter(plane: Aircraft, pilot: bool) -> void:
	visible = true
	_plane = plane
	_pilot = pilot
	_full = false
	_build_strip(pilot)
	if cards_shown < 2 or force_card:
		# the first flights: every key on a card while still on the ground; it folds into the strip in the air
		cards_shown += 1
		_build_card(plane, pilot)
		_card_t = 14.0 if pilot else 7.0
		_strip.visible = false
	elif _card:
		_card.visible = false


## F1 in an aircraft: the full card, or back to the strip.
func toggle_full() -> void:
	if _plane == null or not is_instance_valid(_plane):
		return
	_full = not (_full or (_card != null and _card.visible))
	if _full:
		_build_card(_plane, _pilot)
		_card.visible = true
		_card.modulate.a = 1.0
	elif _card:
		_card.visible = false
	if _strip:
		_strip.visible = not _full


func _fold() -> void:
	if _card:
		_card.visible = false
	if _strip:
		_strip.visible = true


func leave() -> void:
	visible = false
	_plane = null
	_full = false
	if _card:
		_card.queue_free()
		_card = null
	if _strip:
		_strip.queue_free()
		_strip = null


func tick(plane: Aircraft, pilot: bool, delta: float, extra: String = "") -> void:
	var flying := plane.is_flying()
	_alt.visible = flying
	if flying:
		_alt.text = "%d m up" % int(roundf(plane.height_now()))
	(_thr.get_parent() as Control).visible = pilot
	if pilot:
		_thr.value = plane.lever * 100.0
	# the hint stays a moment so it can be read and does not flicker
	var h := plane.hint if pilot else ""
	if pilot and (plane.stuck or plane.upside_t > 1.5):
		h = "Tipped over, nobody hurt - press R to put it back on its wheels"
	if h == "" and pilot:
		h = extra   # the hoops course clock, when nothing more urgent is to be said
	if h != "":
		_hint_now = h
		_hint_hold = 1.2
	elif _hint_hold > 0.0:
		_hint_hold -= delta
	var show := _hint_hold > 0.0
	if show != _hint_box.visible:
		_hint_box.visible = show
	if show and _hint.text != _hint_now:
		_hint.text = _hint_now
	if _card and _card.visible and not force_card and not _full:
		# the pilot's card folds away at the first take-off (the left third of the screen is for looking out);
		# a rider's after a few seconds
		if pilot and flying:
			_fold()
		elif not pilot:
			_card_t -= delta
			if _card_t <= 0.0:
				_fold()
			elif _card_t < 1.0:
				_card.modulate.a = _card_t
