extends RefCounted
## The "How to play" card on the UI kit (art seat; ART_UI_PLAN.md 5.3 item 6): three tabs so nothing scrolls at
## 1280x720. Controls are key chips + words in three columns; the rest is short paragraphs in two columns.
## game_ui.open_help() calls build(ui) when menu_new is on. Text lives here (CONTROLS, RANCH, TOWN): a seat that
## changes a key or a rule edits the line here.

const UiKit := preload("res://scripts/ui/ui_kit.gd")
const TABS := ["Controls", "Ranch life", "Town and friends"]

## [column title, [[keys], what], ...]
const CONTROLS := [
	["On foot", [
		[["W", "A", "S", "D"], "Walk"], [["Mouse"], "Look around"], [["Shift"], "Run"], [["Space"], "Jump"],
		[["E"], "Use, talk, pick up, get in"], [["V"], "First or third person"],
		[["Left mouse"], "Throw a snowball, eat a bite"], [["Right mouse"], "Shove · hold to place a thing"],
		[["R"], "Punch (if the host allows it)"], [["F"], "Flop over"], [["G", "B", "K"], "Wave, dance, cheer"],
		[["Q"], "Hold: the wheel (tap: last thing)"], [["X"], "Set down what you carry"], [["Z"], "Into the backpack"], [["1-6"], "Take a pocket out"],
		[["G"], "Hold on a friend: trade"]]],
	["In a car", [
		[["W", "S"], "Gas, brake, reverse"], [["A", "D"], "Steer"], [["Space"], "Handbrake (drift)"],
		[["W+S"], "Burnout: let go of S to launch"], [["R"], "Flip back over"], [["H"], "Horn"], [["L"], "Lights"],
		[["V"], "View from the seat"], [["E"], "Get out"]],
		"With a gun", [
		[["Q"], "Hold: pick it from Weapons"], [["Right mouse"], "Aim"], [["Left mouse"], "Fire"], [["R"], "Reload"]]],
	["Screens", [
		[["J"], "Journal"], [["H"], "What now?"], [["M"], "Map"], [["I"], "Backpack and storage"], [["T"], "Build menu"],
		[["N"], "Ranch Radio"], [["Tab"], "Who is here (hold)"], [["Enter"], "Text chat"], [["C"], "Talk (hold)"],
		[["Esc"], "Pause"], [["F1"], "This page"]]],
]

## [title, text] - BBCode [b] for keys.
const RANCH := [
	["Farming", "Clear the overgrown field squares first ([b]E[/b]). Then press [b]E[/b] to till, plant (the seed: hold [b]Q[/b], Seeds), water and harvest."],
	["Animals", "Buy them at Bramble Livestock Market. Each kind lives in a house you build ([b]T[/b]). Feed and water them: hens lay eggs, cows and goats give milk, sheep grow wool. Animals never die."],
	["Building", "[b]T[/b] opens the build menu on your ranch. A floor first, walls on its edges, a roof on top. A green ghost fits, a red one says why. Repairs work the same: bring the planks, then hammer with [b]E[/b]."],
	["Backpacks", "Everyone has six pockets (Cozy Threads sells bigger backpacks). Hold [b]Q[/b] for the wheel: point at a slice and let go to hold that thing. [b]Z[/b] puts what you hold away, [b]1[/b] to [b]6[/b] take a pocket out, [b]I[/b] shows everything. Hold [b]G[/b] on a friend to trade."],
	["Ice fishing", "At an ice-fishing hut on Glimmerfrost Lake or a hole on the river, press [b]E[/b]. At A BITE! press [b]E[/b] fast, then tap [b]E[/b] to keep the needle in the green."],
	["Day and night", "Eat when your food bar runs low. Sleep in a bed in Grandpa's cabin or on a bedroll. When everyone is in bed it is morning and the ranch is saved."],
]

const TOWN := [
	["Shopping", "What you buy is a real thing: carry it to a vehicle ([b]E[/b] at the back), drive home and set it down. In walk-in stores take things off the shelves and pay at the till."],
	["Selling", "The journal's Prices page says which shop pays full price. Park at its buying door and press [b]E[/b]: the whole load sells at once. The post office's order board pays extra."],
	["Story and jobs", "[b]J[/b] is the journal: the story, chores, orders and prices. [b]H[/b] says what to do now; the gold arrow and the minimap show the way."],
	["The Sheriff", "Delivery trucks carry the stores' stock. Grab a crate and someone may see you: police cars come after you. Get far away, or the ranch pays a fine."],
	["Playing together", "Friends join from the title screen with your code (in your pause menu, [b]Esc[/b]). The money is the ranch's; backpacks are each player's own."],
	["Talking", "Hold [b]C[/b] to talk: people near you hear you. [b]Enter[/b] opens the text chat."],
]

static var _tab := 0


static func build(ui) -> void:
	var v: VBoxContainer = ui._open("help", Vector2(UiKit.px(1180), 0))
	if ui.card_pc:
		ui.card_pc.add_theme_stylebox_override("panel", UiKit.panel_box())
	v.add_theme_constant_override("separation", UiKit.px(12))
	var head := HBoxContainer.new()
	v.add_child(head)
	var tt := UiKit.title("How to play")
	tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tt)
	var esc := HBoxContainer.new()
	esc.add_theme_constant_override("separation", UiKit.px(8))
	esc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	esc.add_child(UiKit.key("F1"))
	esc.add_child(UiKit.key("Esc"))
	esc.add_child(UiKit.label("close", UiKit.T_SMALL, UiKit.INK2))
	head.add_child(esc)
	var body := VBoxContainer.new()
	var row := UiKit.tabs(TABS, _tab, func(i: int) -> void:
		_tab = i
		_fill(body))
	v.add_child(row)
	v.add_child(UiKit.rule())
	v.add_child(body)
	_fill(body)


static func _fill(body: VBoxContainer) -> void:
	for c in body.get_children():
		c.queue_free()
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", UiKit.px(36))
	body.add_child(cols)
	if _tab == 0:
		for col: Array in CONTROLS:
			var c := VBoxContainer.new()
			c.add_theme_constant_override("separation", UiKit.px(6))
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cols.add_child(c)
			var i := 0
			while i < col.size():
				if i > 0:
					c.add_child(UiKit.gap(8))
				c.add_child(UiKit.section(String(col[i])))
				for r: Array in col[i + 1]:
					c.add_child(UiKit.key_row(r[0], String(r[1]), UiKit.T_BODY - 1))
				i += 2
		return
	var src: Array = RANCH if _tab == 1 else TOWN
	var half := int(ceil(src.size() / 2.0))
	for side in 2:
		var c := VBoxContainer.new()
		c.add_theme_constant_override("separation", UiKit.px(6))
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(c)
		for s: Array in src.slice(side * half, side * half + half):
			c.add_child(UiKit.section(String(s[0])))
			var r := RichTextLabel.new()
			r.bbcode_enabled = true
			r.fit_content = true
			r.scroll_active = false
			r.text = String(s[1])
			var f := UiKit.font("body")
			var fb := UiKit.font("bold")
			if f:
				r.add_theme_font_override("normal_font", f)
			if fb:
				r.add_theme_font_override("bold_font", fb)
			r.add_theme_font_size_override("normal_font_size", UiKit.px(UiKit.T_BODY - 1))
			r.add_theme_font_size_override("bold_font_size", UiKit.px(UiKit.T_BODY - 1))
			r.add_theme_color_override("default_color", UiKit.INK)
			c.add_child(r)
			c.add_child(UiKit.gap(6))
