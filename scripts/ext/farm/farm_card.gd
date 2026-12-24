class_name FarmCard
extends CanvasLayer
## Farm seat: the status card. Looking at one of your animals (it is your E target) shows a small paper card:
## name and kind, age, fed and watered ticks, what it gives and when, what it sells for, and the "Keeps" heart
## (K switches it). The card follows the play screen's prompt signal: nothing is done while you look elsewhere.

const INK := Color("#3b2a20")
const PAPER := Color("#f6ecda")
const GOLD := Color("#d9962b")
const DIM := Color("#8a7360")
const RED_INK := Color("#a23b2c")

var _panel: PanelContainer
var _title: Label
var _kind: Label
var _heart: Label
var _rows: VBoxContainer
var _hint: Label
var _id := 0
var _sig := ""


func _ready() -> void:
	layer = 3
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER
	sb.border_color = INK
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 12
	sb.shadow_color = Color(0.1, 0.07, 0.05, 0.25)
	sb.shadow_size = 6
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -330.0
	_panel.offset_right = -26.0
	_panel.offset_top = -40.0
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	_panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	_title = _text("", 26, INK, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_heart = _text("", 24, GOLD, true)
	head.add_child(_heart)
	_kind = _text("", 16, DIM, false)
	v.add_child(_kind)
	var line := ColorRect.new()
	line.color = Color(INK.r, INK.g, INK.b, 0.35)
	line.custom_minimum_size = Vector2(0, 2)
	v.add_child(line)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 1)
	v.add_child(_rows)
	_hint = _text("", 14, DIM, false)
	v.add_child(_hint)
	Events.interact_prompt.connect(_on_prompt)
	Game.animals_changed.connect(_on_changed)


func _font(hand: bool) -> Font:
	var gui := get_tree().get_first_node_in_group("game_ui")
	if gui == null:
		return null
	var f: Variant = gui.get("font_hand" if hand else "font_body")
	return f if f is Font else null


func _text(t: String, size: int, col: Color, hand: bool) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	var f := _font(hand)
	if f:
		l.add_theme_font_override("font", f)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _target() -> Animal:
	var p := get_tree().get_first_node_in_group("local_player")
	if p == null or p.get("interact_target") == null:
		return null
	var t: Variant = p.get("interact_target")
	return t as Animal if is_instance_valid(t) and t is Animal else null


func _on_prompt(_text_now: String) -> void:
	var a := _target()
	var id := a.animal_id if a != null else 0
	if id == _id:
		return        # still the same animal (or still none): nothing to do
	_id = id
	_sig = ""
	_show()


func _on_changed() -> void:
	if _id != 0:
		_show()


## Everything the card says about one animal row: {title, kind, keeps, rows: [[text, mark]], hint}.
## mark: 1 = a gold tick, -1 = missing (red), 0 = plain. The same on every PC.
static func facts(a: Dictionary) -> Dictionary:
	var type := String(a.get("type", ""))
	var def: Dictionary = Defs.animal(type)
	var now := Game.abs_hours()
	var baby := Game.is_baby(a)
	var nm := String(a.get("name", ""))
	var kind := Game.baby_name(type) if baby else Defs.animal_name(type)
	var out := {"title": nm if nm != "" else Game.cap_first(kind), "keeps": is_same(a.get("keeps"), true), "rows": [], "hint": ""}
	var rows: Array = out.rows
	var at := String(a.get("at", "house"))
	var home := FarmHouses.house_of(a)
	# age
	var age_txt := "grown"
	if baby:
		var days := (1.0 - Game._num(a.get("age"), 1.0)) * clampf(Game._num(def.get("baby_days"), Game.BABY_DAYS), 0.25, 30.0)
		age_txt = "grows up in %s" % _span(days * 24.0)
	elif def.has("grow_days") and not is_same(a.get("grown"), true):
		var left := maxf(0.0, float(def.grow_days) - Game._num(a.get("growth"), 0.0))
		age_txt = "ready to sell in %s" % _span(left * 24.0)
	elif def.has("grow_days"):
		age_txt = "grown: ready to sell"
	var where := Game.cap_first(FarmHouses.label(home)) if home != "" else ("On the rope" if at.begins_with("lead:") else ("Loose" if at == "loose" else "Market yard"))
	out["kind"] = "%s  ·  %s" % [Game.cap_first(kind) if nm != "" else where, age_txt]
	if at == "market":
		rows.append(["Waits at the market yard", 0])
		rows.append(["E: lead it home on the rope, or have it delivered" if FarmLead.is_big(type) else "Take it home or have it delivered", 0])
		return out
	if at == "loose":
		rows.append(["Stands here, safe and sound", 0])
		rows.append(["E: lead it on the rope" if FarmLead.is_big(type) else "E: catch it and carry it home", 0])
		return out
	if home == "":
		rows.append(["On its way to the ranch", 0])
		return out
	if nm != "":
		rows.append(["Lives in the %s" % FarmHouses.label(home), 0])
	var fed := FarmHouses.fed(home, now)
	var wat := FarmHouses.watered(home, now)
	rows.append(["Fed" if fed else "Hungry: the feed trough is empty", 1 if fed else -1])
	rows.append(["Watered" if wat else "Thirsty: the water trough is empty", 1 if wat else -1])
	var prod := String(def.product)
	if prod != "" and not baby:
		var pn := Defs.item_name(prod)
		if is_same(a.get("ready"), true):
			rows.append(["%s ready" % pn, 1])
		elif fed and wat:
			rows.append(["%s in %s" % [pn, _span(maxf(0.0, Game._num(a.get("next"), now) - now))], 0])
		else:
			rows.append(["No %s without feed and water" % pn.to_lower(), -1])
	if Game.is_expecting(a):
		rows.append(["Sitting on an egg" if Game.hatches(type) else "A baby is on the way", 1])
	if int(Game._num(a.get("pet"), -1.0)) == Game.day:
		rows.append(["Petted today", 1])
	rows.append(["Sells alive for %s" % Defs.money(Game.animal_value(a)), 0])
	out["hint"] = "K: let it go again (sell or butcher)" if out.keeps else "K: mark as Keeps (never sold by mistake)"
	if FarmLead.is_big(type):
		out["hint"] = String(out.hint) + "
Hold E: lead it on the rope"
	return out


## "3 h", "1 day 4 h", "2 days".
static func _span(hours: float) -> String:
	var h := int(ceil(hours))
	if h < 24:
		return "%d h" % maxi(1, h)
	var d := h / 24
	var r := h % 24
	return "%d day%s%s" % [d, "" if d == 1 else "s", "" if r == 0 else " %d h" % r]


func _show() -> void:
	var a := FarmExt.animal(_id) if _id != 0 else {}
	if a.is_empty():
		_panel.visible = false
		_id = 0
		return
	var f := facts(a)
	var sig := JSON.stringify(f)
	_panel.visible = true
	if sig == _sig:
		return
	_sig = sig
	_title.text = String(f.title)
	_kind.text = String(f.kind)
	_heart.text = "♥ Keeps" if bool(f.keeps) else ""
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for r: Array in f.rows:
		var mark := int(r[1])
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		var m := _text("✓" if mark > 0 else ("✗" if mark < 0 else "·"), 18, GOLD if mark > 0 else (RED_INK if mark < 0 else DIM), false)
		m.custom_minimum_size.x = 16
		h.add_child(m)
		h.add_child(_text(String(r[0]), 17, INK if mark >= 0 else RED_INK, false))
		_rows.add_child(h)
	_hint.text = String(f.hint)
	_hint.visible = _hint.text != ""


func _unhandled_input(event: InputEvent) -> void:
	if _id == 0 or not _panel.visible or not event.is_action_pressed(FarmYard.A_KEEP):
		return
	var a := FarmExt.animal(_id)
	if a.is_empty() or FarmHouses.house_of(a) == "":
		return
	Game.request("farm_keep", [_id, 0 if is_same(a.get("keeps"), true) else 1])
	get_viewport().set_input_as_handled()
