class_name MoneyDesk
extends Node3D
## The Snowcap Savings front door: E opens the bank's passbook card (money_ledger.gd), the card
## redraws when the shared account changes, and on the host this node settles every new morning
## (interest in, loan payment out).

const PANEL := "money_bank"
const STALL_PANEL := "money_stall"

static var dragging := false   # a price slider is held: do not redraw the card under the mouse
var _tick := 0.0

var _poll := 0.0
var _redraw_due := false


func _ready() -> void:
	var d := MoneyExt.door()
	var p := Vector3(d.x, MapBuilder.height(d.x, d.y) + 1.0, d.y)
	Interactable.make(self, p, 3.2, _prompt, _use, "SnowcapTeller")
	Game.ext_changed.connect(_on_ext_changed)
	Events.wallet_changed.connect(_on_wallet)
	Game.day_started.connect(_on_day)


func _prompt(_p: Node) -> String:
	return "E: %s  (savings, small loans)" % MoneyExt.BANK


func _use(_p: Node) -> void:
	open_panel(get_tree())


func _on_ext_changed(seat: String) -> void:
	if seat == "money":
		_redraw_soon()


func _on_wallet(_w: int) -> void:
	_redraw_soon()


func _on_day(_d: int) -> void:
	if multiplayer.is_server() and Game.active:
		MoneyExt.settle_mornings()


func _process(delta: float) -> void:
	if _redraw_due:
		_redraw_due = false
		var gui := get_tree().get_first_node_in_group("game_ui")
		if gui and String(gui.get("open_panel")) == PANEL:
			open_panel(get_tree())
		elif gui and String(gui.get("open_panel")) == STALL_PANEL:
			if dragging:
				_redraw_due = true
			else:
				open_stall(get_tree())
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		if MoneyExt.MARKET_ON and multiplayer.is_server() and Game.active:
			MoneyMarket.host_tick()
	_poll -= delta
	if _poll > 0.0:
		return
	_poll = 2.0
	if multiplayer.is_server() and Game.active:
		MoneyExt.settle_mornings()


func _redraw_soon() -> void:
	_redraw_due = true


# ------------------------------------------------------------------------------ the card
static func open_panel(tree: SceneTree) -> void:
	MoneyLedger.open(tree)


## The stall card: what is on sale (price slider, take back) and what the storage could put out.
static func open_stall(tree: SceneTree) -> void:
	MoneyStallCard.open(tree)


## Money with cents when it has any ("$8", "$10.40").
static func _cents(c: int) -> String:
	if c % 100 == 0:
		return Defs.money(c)
	return "%s.%02d" % [Defs.money(c), absi(c) % 100]


static func _kind_text(k: String) -> String:
	match k:
		"dep":
			return "Put in"
		"wd":
			return "Taken out"
		"int":
			return "Interest"
		"loan":
			return "Borrowed"
		"pay":
			return "Loan paid"
		"miss":
			return "Missed payment"
	return k


static func _dim(gui: Node, text: String, size: int) -> Label:
	var l: Label = gui._label(text, size, true)
	l.add_theme_color_override("font_color", Color("#8a7360"))
	l.custom_minimum_size.x = 540
	return l


static func _head(gui: Node, text: String) -> Label:
	var l: Label = gui._label(text, 21)
	l.add_theme_color_override("font_color", Color("#3b2a20"))
	return l


## A small figure: grey caption over a big ink number, with a thin gold rule under it.
static func _figure(gui: Node, caption: String, value: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var c: Label = gui._label(caption, 16)
	c.add_theme_color_override("font_color", Color("#8a7360"))
	box.add_child(c)
	var n: Label = gui._label(value, 30)
	n.add_theme_color_override("font_color", Color("#3b2a20"))
	box.add_child(n)
	var rule := ColorRect.new()
	rule.color = Color("#d9962b")
	rule.custom_minimum_size = Vector2(120, 2)
	box.add_child(rule)
	return box
