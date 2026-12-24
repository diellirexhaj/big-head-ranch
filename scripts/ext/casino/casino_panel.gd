class_name CasinoPanel
extends CanvasLayer
## The Lucky Reindeer's own card: dark green felt with a brass edge, a reindeer emblem, the reels in a brass
## frame, your chips drawn as stacks and the odds on a small ivory card. (Each business has its own look.)
## Every button only ASKS the host (Game.request); the host checks and decides, then everyone sees it.
## Keys: Space = spin, A / D = bet down / up, Esc = leave. The mouse works on every button.

const FONT := "res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf"
const FONT_XMAS := "res://assets/fonts/mountainsofchristmas/MountainsofChristmas-Bold.ttf"
const FELT := Color("#1f4634")
const FELT_DARK := Color("#163528")
const BRASS := Color("#c9a24f")
const IVORY := Color("#f1e8d2")
const INK := Color("#2e231b")
## ONE accent: brass. Text on the felt is ivory; text on the ivory odds card is ink.
const GOLD := BRASS
const SOFT := Color("#b9c4b3")


## Reindeer emblem in a brass ring (drawn in code).
class Emblem extends Control:
	func _ready() -> void:
		custom_minimum_size = Vector2(56, 56)
	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 27.0, Color("#c9a24f"))
		draw_circle(c, 24.0, Color("#163528"))
		CasinoReels.draw_symbol(self, CasinoRules.DEER, c + Vector2(0, 3), 56.0)


## The player's chips as little stacks of red / green / brass chips (10 to a stack, at most 6 stacks).
class ChipStacks extends Control:
	var chips := 0
	func _ready() -> void:
		custom_minimum_size = Vector2(240, 46)
	func set_chips(n: int) -> void:
		if n != chips:
			chips = n
			queue_redraw()
	func _draw() -> void:
		var cols := [Color("#b8323a"), Color("#2f7d4a"), Color("#c9a24f"), Color("#e9e1cc")]
		var left := chips
		for st in 6:
			if left <= 0:
				break
			var n := mini(left, 10)
			left -= n
			var x := 22.0 + st * 38.0
			for k in n:
				var y := 40.0 - k * 3.6
				var col: Color = cols[st % 4]
				draw_rect(Rect2(x - 15, y - 3, 30, 4), col.darkened(0.35))
				draw_rect(Rect2(x - 15, y - 4.5, 30, 3), col)
				draw_rect(Rect2(x - 4, y - 4.5, 8, 3), Color("#f1e8d2"))
		if chips > 60:
			draw_string(ThemeDB.fallback_font, Vector2(4, 12), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#f1e8d2"))

var hall: CasinoHall
var machine := -1          # -1 = chip counter, 0/1 = slot machine, 2 = wheel
var bet := 1
var _font: Font
var _card: PanelContainer
var _odds: PanelContainer
var _info: Label
var _result: Label
var _view: TextureRect
var _wheel_view: Control
var _bet_lbl: Label
var _spin_btn: Button
var _age := 0.0
var _closed := false
var _last_seq := -1
var _stacks: ChipStacks


static func open(h: CasinoHall, m: int) -> CasinoPanel:
	if h == null or h.get_tree().root.has_node("CasinoPanel"):
		return null
	var o := CasinoPanel.new()
	o.name = "CasinoPanel"
	o.hall = h
	o.machine = m
	h.get_tree().root.add_child(o)
	return o


func _ready() -> void:
	layer = 80
	_font = load(FONT) if ResourceLoader.exists(FONT) else null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_card = _paper(PanelContainer.new(), 14)
	add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_card.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	head.add_child(Emblem.new())
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", -4)
	head.add_child(hv)
	var house := _lbl("The Lucky Reindeer", 30, BRASS)
	if ResourceLoader.exists(FONT_XMAS):
		house.add_theme_font_override("font", load(FONT_XMAS))
	hv.add_child(house)
	hv.add_child(_lbl((CasinoRules.TITLE[machine] if machine >= 0 else "Chips counter") + "   ·   play money only", 15, SOFT))
	v.add_child(_rule())
	if machine >= 0 and CasinoRules.KIND[machine] == "slot":
		var frame := PanelContainer.new()
		var fs := StyleBoxFlat.new()
		fs.bg_color = Color("#2a1712")
		fs.set_corner_radius_all(8)
		fs.set_border_width_all(5)
		fs.border_color = BRASS
		fs.content_margin_left = 6
		fs.content_margin_right = 6
		fs.content_margin_top = 6
		fs.content_margin_bottom = 6
		frame.add_theme_stylebox_override("panel", fs)
		v.add_child(frame)
		_view = TextureRect.new()
		_view.texture = hall.slot_vps[machine].get_texture()
		_view.custom_minimum_size = Vector2(416, 312)
		_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		frame.add_child(_view)
	elif machine >= 0:
		_wheel_view = Control.new()
		_wheel_view.custom_minimum_size = Vector2(448, 360)
		v.add_child(_wheel_view)
		_view = TextureRect.new()
		_view.texture = hall.wheel_vp.get_texture()
		_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_view.size = Vector2(330, 330)
		_view.position = Vector2(59, 24)
		_view.pivot_offset = Vector2(165, 165)
		_wheel_view.add_child(_view)
		var ptr := Polygon2D.new()
		ptr.polygon = PackedVector2Array([Vector2(214, 12), Vector2(234, 12), Vector2(224, 40)])
		ptr.color = Color("#c8323a")
		_wheel_view.add_child(ptr)
	_result = _lbl("", 20, GOLD)
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_result)
	var chip_row := HBoxContainer.new()
	chip_row.alignment = BoxContainer.ALIGNMENT_CENTER
	chip_row.add_theme_constant_override("separation", 10)
	v.add_child(chip_row)
	_stacks = ChipStacks.new()
	chip_row.add_child(_stacks)
	_info = _lbl("", 16, IVORY)
	chip_row.add_child(_info)
	v.add_child(_rule())
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	if machine < 0:
		for n: int in CasinoRules.BUY_STEPS:
			var amount := n
			row.add_child(_btn("Buy %d  (%s)" % [n, Defs.money(n * CasinoRules.CHIP)], func() -> void: buy(amount)))
		row.add_child(_btn("Cash out all", func() -> void: cash_all()))
	else:
		row.add_child(_btn("Bet -", func() -> void: _bet(-1)))
		_bet_lbl = _lbl("", 18, IVORY)
		_bet_lbl.custom_minimum_size = Vector2(110, 0)
		_bet_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(_bet_lbl)
		row.add_child(_btn("Bet +", func() -> void: _bet(1)))
		_spin_btn = _btn("Spin  (Space)", func() -> void: spin())
		row.add_child(_spin_btn)
	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("separation", 8)
	v.add_child(row2)
	row2.add_child(_btn("Odds card", func() -> void: toggle_odds()))
	row2.add_child(_btn("Leave  (Esc)", func() -> void: _shut()))
	_build_odds()
	get_viewport().size_changed.connect(_layout)
	Game.ext_changed.connect(_on_ext)
	Events.wallet_changed.connect(func(_w: int) -> void: _refresh())
	if machine >= 0:
		_last_seq = int(CasinoExt.machines[machine][0])
	_refresh()
	_layout.call_deferred()
	SoundDirector.ui("chip", -6.0)


func _paper(p: PanelContainer, pad: int, ivory: bool = false) -> PanelContainer:
	var ps := StyleBoxFlat.new()
	ps.bg_color = IVORY if ivory else FELT
	ps.set_corner_radius_all(6 if ivory else 14)
	ps.set_border_width_all(2 if ivory else 4)
	ps.border_color = BRASS.darkened(0.15) if ivory else BRASS
	ps.content_margin_left = pad + 6
	ps.content_margin_right = pad + 6
	ps.content_margin_top = pad
	ps.content_margin_bottom = pad
	ps.shadow_color = Color(0, 0, 0, 0.25)
	ps.shadow_size = 8
	p.add_theme_stylebox_override("panel", ps)
	return p


func _lbl(t: String, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_size_override("font_size", fs)
	if _font:
		l.add_theme_font_override("font", _font)
	return l


func _ink_rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(INK, 0.3)
	r.custom_minimum_size = Vector2(0, 1)
	return r


func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(BRASS, 0.45)
	r.custom_minimum_size = Vector2(0, 2)
	return r


func _btn(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	if _font:
		b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 16)
	for st: String in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = {"normal": FELT_DARK, "hover": Color("#24543e"), "pressed": Color("#2e3a22"), "disabled": Color("#1a3a2c")}[st]
		sb.set_corner_radius_all(16)
		sb.set_border_width_all(2)
		sb.border_color = BRASS if st != "disabled" else Color(BRASS, 0.35)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", IVORY)
	b.add_theme_color_override("font_hover_color", Color("#fff6dc"))
	b.add_theme_color_override("font_pressed_color", BRASS)
	b.add_theme_color_override("font_disabled_color", Color(SOFT, 0.6))
	b.custom_minimum_size = Vector2(0, 34)
	b.pressed.connect(cb)
	return b


func _build_odds() -> void:
	_odds = _paper(PanelContainer.new(), 12, true)
	_odds.visible = false
	add_child(_odds)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	_odds.add_child(v)
	var t := _lbl("Odds card", 22, INK)
	if ResourceLoader.exists(FONT_XMAS):
		t.add_theme_font_override("font", load(FONT_XMAS))
	v.add_child(t)
	for kind: String in ["slot", "wheel"]:
		v.add_child(_ink_rule())
		var lines := CasinoRules.odds_lines(kind)
		for i in lines.size():
			v.add_child(_lbl(lines[i], 15 if i > 0 else 16, Color("#7a1f26") if i == lines.size() - 1 else (INK if i == 0 else Color("#5a4a3c"))))
	v.add_child(_ink_rule())
	v.add_child(_lbl("Pretend chips only: $1 each from the ranch wallet,\nat most %d bought per player per game day.\nCash out any time - the chips go back as money." % CasinoRules.DAILY_CAP, 14, INK))


func _layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	_card.reset_size()
	_odds.reset_size()
	var both := _card.size.x + (_odds.size.x + 16.0 if _odds.visible else 0.0)
	var x := floorf((vs.x - both) * 0.5)
	_card.position = Vector2(x, floorf((vs.y - _card.size.y) * 0.5))
	_odds.position = Vector2(x + _card.size.x + 16.0, floorf((vs.y - _odds.size.y) * 0.5))


func _me() -> String:
	return Net.player_name(Net.my_id())


func _refresh() -> void:
	if _closed:
		return
	var nm := _me()
	var chips := CasinoExt.chips_of(nm)
	# while my own spin is still turning, do not give the result away early
	if machine >= 0 and hall.spinning(machine) and String(CasinoExt.machines[machine][6]) == nm:
		chips -= int(CasinoExt.machines[machine][5])
	var line := "Your chips: %d\nRanch wallet: %s" % [chips, Defs.money(Game.wallet)]
	if machine < 0:
		line += "\nStill to buy today: %d" % CasinoExt.buy_left(nm)
	_info.text = line
	if _stacks:
		_stacks.set_chips(chips)
	if _bet_lbl:
		bet = clampi(bet, CasinoRules.BET_MIN, CasinoRules.BET_MAX)
		_bet_lbl.text = "Bet: %d" % bet
	if _spin_btn:
		_spin_btn.disabled = hall.spinning(machine)


func _process(delta: float) -> void:
	_age += delta
	if not is_instance_valid(hall) or not hall.is_inside_tree():
		_shut()
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _wheel_view and _view:
		_view.rotation = -hall.wheel_angle
	if _spin_btn and _spin_btn.disabled != hall.spinning(machine):
		_refresh()
		if not hall.spinning(machine):
			_show_result()


func _on_ext(seat: String) -> void:
	if seat != "casino" or _closed:
		return
	if machine >= 0:
		var row: Array = CasinoExt.machines[machine]
		if int(row[0]) != _last_seq:
			_last_seq = int(row[0])
			_result.text = "spinning..." if String(row[6]) == _me() else "%s is playing..." % String(row[6])
	_refresh()


func _show_result() -> void:
	if machine < 0:
		return
	var row: Array = CasinoExt.machines[machine]
	if int(row[0]) == 0:
		return
	var who := String(row[6])
	var win := int(row[5])
	if who == _me():
		_result.text = ("You won %d %s!" % [win, "chip" if win == 1 else "chips"]) if win > 0 else "No win this time."
		if win > 0:
			_result.pivot_offset = _result.size * 0.5
			_result.scale = Vector2(1.25, 1.25)
			create_tween().tween_property(_result, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_result.text = ("%s won %d %s!" % [who, win, "chip" if win == 1 else "chips"]) if win > 0 else "%s: no win this time." % who


func _input(event: InputEvent) -> void:
	if _closed or event is InputEventMouseMotion:
		return
	if event.is_action_pressed("pause"):
		_shut()
	elif machine >= 0 and _age > 0.2 and event.is_action_pressed("jump"):
		spin()
	elif machine >= 0 and event.is_action_pressed("move_left"):
		_bet(-1)
	elif machine >= 0 and event.is_action_pressed("move_right"):
		_bet(1)
	elif event is InputEventKey or event is InputEventJoypadButton:
		pass
	else:
		return
	get_viewport().set_input_as_handled()


func _bet(d: int) -> void:
	bet = clampi(bet + d, CasinoRules.BET_MIN, CasinoRules.BET_MAX)
	SoundDirector.ui("chip", -8.0)
	_refresh()


func buy(n: int) -> void:
	Game.request("casino_buy", [n])
	SoundDirector.ui("chip", -4.0)


func cash_all() -> void:
	var c := CasinoExt.chips_of(_me())
	if c > 0:
		Game.request("casino_cash", [c])
		SoundDirector.ui("chip", -4.0)


func spin() -> void:
	if machine < 0 or hall.spinning(machine):
		return
	if CasinoExt.chips_of(_me()) < bet:
		_result.text = "Not enough chips - buy some at the counter."
		return
	Game.request("casino_spin", [machine, bet])


func toggle_odds() -> void:
	_odds.visible = not _odds.visible
	_layout()


func _shut() -> void:
	if _closed:
		return
	_closed = true
	if not Settings.cl_bot and Settings.cl_shot == "":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	queue_free()
