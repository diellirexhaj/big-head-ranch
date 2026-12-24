class_name SocialBoxHud
extends CanvasLayer
## The boxing card on the screen of everyone near the ring while a fight is on (social seat): both names with
## their stars and stamina bars, the round and its clock, the referee's count, the winner, the bets, and the
## keys for the two boxers. Calm ranch-journal paper with one gold accent. Hidden (and idle) otherwise.

const UiKit := preload("res://scripts/ui/ui_kit.gd")

var box: SocialBox
var _top: PanelContainer
var _names: Array[Label] = []
var _stars: Array[Label] = []
var _bars: Array[ProgressBar] = []
var _mid: Label
var _sub: Label
var _big: Label
var _keys: PanelContainer
var _keys_text: Label
var _check_t := 0.0


func _ready() -> void:
	layer = 6
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_top = PanelContainer.new()
	_top.add_theme_stylebox_override("panel", UiKit.panel_box())
	_top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_top.offset_left = -UiKit.px(380)
	_top.offset_right = UiKit.px(380)
	_top.offset_top = UiKit.px(14)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_top)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiKit.px(18))
	_top.add_child(row)
	for side in 2:
		var col := VBoxContainer.new()
		col.custom_minimum_size = Vector2(UiKit.px(250), 0)
		col.add_theme_constant_override("separation", UiKit.px(4))
		var nl := UiKit.label("", UiKit.T_SECTION, SocialBoxBuild.RED if side == 0 else SocialBoxBuild.BLUE, "head")
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if side == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		var sl := UiKit.label("", UiKit.T_BODY, UiKit.GOLD_DARK, "bold")
		sl.horizontal_alignment = nl.horizontal_alignment
		var bar := ProgressBar.new()
		bar.max_value = SocialBoxRules.STAM_MAX
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(UiKit.px(250), UiKit.px(14))
		bar.fill_mode = ProgressBar.FILL_BEGIN_TO_END if side == 0 else ProgressBar.FILL_END_TO_BEGIN
		bar.add_theme_stylebox_override("background", UiKit.box(UiKit.PAPER3, UiKit.LINE, 1, UiKit.px(6)))
		bar.add_theme_stylebox_override("fill", UiKit.box(UiKit.GOLD, UiKit.GOLD_DARK, 1, UiKit.px(6)))
		col.add_child(nl)
		col.add_child(bar)
		col.add_child(sl)
		_names.append(nl)
		_stars.append(sl)
		_bars.append(bar)
		if side == 0:
			row.add_child(col)
			var midc := VBoxContainer.new()
			midc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_mid = UiKit.label("", UiKit.T_TITLE, UiKit.INK, "head")
			_mid.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_sub = UiKit.label("", UiKit.T_SMALL, UiKit.INK2)
			_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			midc.add_child(_mid)
			midc.add_child(_sub)
			row.add_child(midc)
		else:
			row.add_child(col)
	_big = UiKit.label("", 120, UiKit.CREAM, "head")
	_big.add_theme_color_override("font_outline_color", UiKit.INK)
	_big.add_theme_constant_override("outline_size", UiKit.px(16))
	_big.set_anchors_preset(Control.PRESET_CENTER)
	_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big.offset_left = -UiKit.px(400)
	_big.offset_right = UiKit.px(400)
	_big.offset_top = -UiKit.px(200)
	_big.offset_bottom = -UiKit.px(40)
	root.add_child(_big)
	_keys = PanelContainer.new()
	_keys.add_theme_stylebox_override("panel", UiKit.panel_box())
	_keys.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_keys.offset_left = -UiKit.px(380)
	_keys.offset_right = UiKit.px(380)
	_keys.offset_top = -UiKit.px(150)
	_keys.offset_bottom = -UiKit.px(90)
	_keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keys_text = UiKit.label("", UiKit.T_SMALL, UiKit.INK)
	_keys_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_keys.add_child(_keys_text)
	root.add_child(_keys)
	visible = false


func refresh() -> void:
	_check_t = 0.0


func _process(delta: float) -> void:
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = 0.4
		var st := String(SocialBox.m.get("st", "idle"))
		var me := get_tree().get_first_node_in_group("local_player") as Node3D
		var want := st != "idle" and me != null and box != null and me.global_position.distance_to(box.ring_mid()) < SocialBox.HUD_NEAR
		if want != visible:
			visible = want
	if visible:
		_fill()


func _fill() -> void:
	var m := SocialBox.m
	var st := String(m.get("st", "idle"))
	var me := Net.my_id()
	for side in 2:
		var k := "a" if side == 0 else "b"
		var nm := String(m.get("n" + k, ""))
		_names[side].text = nm if nm != "" else "(free corner)"
		var stars := int(m.get("k" + k, 0))
		_stars[side].text = "★".repeat(stars) + "☆".repeat(maxi(0, SocialBoxRules.STARS - stars)) + "   %d pts" % int(m.get("p" + k, 0))
		_bars[side].value = float(m.get("s" + k, 0.0))
	var c := box.clock()
	_sub.text = ""
	_big.text = ""
	match st:
		"wait":
			_mid.text = "Glove up"
			_sub.text = "a friend presses E at the free corner post"
		"bets":
			_mid.text = "Bets close in %d" % ceili(c)
			_sub.text = "pot %s - bet $10 at the slates by the ring" % Defs.money(int(m.get("pot", 0)))
		"bell":
			_mid.text = "Seconds out"
			_big.text = "ROUND %d" % int(m.get("rnd", 1))
		"fight":
			_mid.text = "Round %d   %d:%02d" % [int(m.get("rnd", 1)), int(c) / 60, int(c) % 60]
			_sub.text = ("pot %s" % Defs.money(int(m.get("pot", 0)))) if int(m.get("pot", 0)) > 0 else "three rounds - a clean hook on a tired boxer knocks him down"
		"down":
			_mid.text = "%s is down" % (String(m.na) if int(m.get("dn", 0)) == int(m.get("a", 0)) else String(m.nb))
			_big.text = str(int(m.get("cnt", 0))) if int(m.get("cnt", 0)) > 0 else "DOWN!"
		"break":
			_mid.text = "Break"
			_sub.text = "round %d in %d" % [int(m.get("rnd", 1)) + 1, ceili(c)]
		"over":
			var w := int(m.get("win", 0))
			_mid.text = "Winner!" if w > 0 else "A draw"
			_big.text = (("%s WINS" % (String(m.na) if w == int(m.a) else String(m.nb))) if w > 0 else "DRAW")
			_sub.text = "the champion's belt goes to the winner" if w > 0 else "bets go back"
	var boxer := SocialBox.is_boxer(me)
	_keys.visible = boxer and st in ["wait", "bets", "bell", "fight", "break"]
	if _keys.visible:
		_keys_text.text = "Left mouse  jab      hold Right mouse  hook      Space  block      A or D twice  dodge\nPunching and blocking tire you; rest to get your breath back."
