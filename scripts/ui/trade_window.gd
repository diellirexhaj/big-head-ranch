class_name TradeWindow
extends RefCounted
## The trade paper (GAME_DESIGN 6.7) for the two players in a trade: what you give on the left, what your friend
## gives on the right, your pockets under it (click one to put it up or take it back), "Shake on it". Any change
## clears both ticks; the host swaps when both have shaken. Built through GameUI._open ("trade").

const UiKit := preload("res://scripts/ui/ui_kit.gd")


static func open(ui: Node, t: Dictionary) -> void:
	var me := Net.my_id()
	var mine_a := int(t.a) == me
	var other := int(t.b) if mine_a else int(t.a)
	var mine: Array = t.pa if mine_a else t.pb
	var theirs: Array = t.pb if mine_a else t.pa
	var my_ok := bool(t.ka) if mine_a else bool(t.kb)
	var their_ok := bool(t.kb) if mine_a else bool(t.ka)
	var fname := Net.player_name(other)
	var v: VBoxContainer = ui._open("trade", Vector2(UiKit.px(880), 0))
	v.add_theme_constant_override("separation", UiKit.px(12))
	var head := HBoxContainer.new()
	var tt := UiKit.title("Trade with %s" % fname)
	tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tt)
	head.add_child(BackpackScreen.hint_chip("Esc", "call it off"))
	v.add_child(head)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", UiKit.px(24))
	v.add_child(cols)
	cols.add_child(_side("You give", mine, my_ok, "You shook on it"))
	cols.add_child(_side("%s gives" % fname, theirs, their_ok, "%s shook on it" % fname))
	v.add_child(UiKit.rule())
	v.add_child(UiKit.label("Your pockets - click one to put it on the table or take it back", UiKit.T_SMALL, UiKit.INK2, "bold"))
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", UiKit.px(8))
	g.add_theme_constant_override("v_separation", UiKit.px(8))
	v.add_child(g)
	var items := Game.backpack_items(me)
	var cap := Game.backpack_cap(me)
	var up: Dictionary = {}
	for e: Array in mine:
		up[int(e[0])] = true
	var first: Control = null
	for i in maxi(cap, 6):
		var s := BagSlot.new()
		s.setup(i, WheelItems._word_entry(String(items[i]), false) if i < items.size() else {}, up.has(i))
		s.draggable = false
		s.locked = i >= cap
		s.chosen.connect(func(n: int) -> void:
			if n < Game.backpack_items(me).size():
				Game.request("social_trade_put", [n]))
		g.add_child(s)
		if first == null and i < items.size():
			first = s
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiKit.px(12))
	var shake_cb := func() -> void:
		Game.request("social_trade_ok", [0 if my_ok else 1])
	var shake := UiKit.button("Shake on it" if not my_ok else "Take my hand back", shake_cb, "primary" if not my_ok else "secondary")
	shake.disabled = mine.is_empty() and theirs.is_empty()
	row.add_child(shake)
	var off_cb := func() -> void:
		Game.request("social_trade_close")
		ui._close_panel()
	row.add_child(UiKit.button("Call it off", off_cb))
	var note := UiKit.label("Both shake, then the things change backpacks." if not (my_ok or their_ok) else ("Waiting for %s to shake." % fname if my_ok else "%s is waiting for you." % fname), UiKit.T_SMALL, UiKit.INK2)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(note)
	v.add_child(row)
	(first if first else shake).call_deferred("grab_focus")


static func _side(title: String, list: Array, ok: bool, ok_text: String) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UiKit.px(8))
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UiKit.section(title))
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", UiKit.px(8))
	g.add_theme_constant_override("v_separation", UiKit.px(8))
	v.add_child(g)
	for i in SocialTrade.MAX_PUT:
		var s := BagSlot.new()
		s.setup(-2, WheelItems._word_entry(String(list[i][1]), false) if i < list.size() else {}, false)
		s.draggable = false
		s.focus_mode = Control.FOCUS_NONE
		g.add_child(s)
	var names: Array = []
	for e: Array in list:
		names.append(Defs.carry_name(String(e[1])))
	var l := UiKit.label(", ".join(names) if not names.is_empty() else "Nothing yet", UiKit.T_SMALL, UiKit.INK if not names.is_empty() else UiKit.INK2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(UiKit.px(300), 0)
	v.add_child(l)
	var tick := HBoxContainer.new()
	tick.add_theme_constant_override("separation", UiKit.px(6))
	tick.add_child(UiGlyph.icon("ready" if ok else "time", UiKit.px(18), UiKit.GOOD if ok else UiKit.INK2))
	tick.add_child(UiKit.label(ok_text if ok else "Not shaken yet", UiKit.T_SMALL, UiKit.GOOD if ok else UiKit.INK2, "bold" if ok else "body"))
	v.add_child(tick)
	return v
