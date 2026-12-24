class_name BackpackScreen
extends RefCounted
## The backpack screen (I), on the UI kit (ART_UI_PLAN 5.3 / 7.7): tabs (Backpack, Ranch storage, Gear), a grid
## of 64 px slots (6 across, gap 8), the picked thing's card on the right (340 wide: picture, name, one line,
## Use / Drop / Give). Drag a pocket onto another to swap them, onto the hands to take it out, the hands onto a
## pocket to put it away. The wheel (Q) does the quick picking; this screen is for looking, sorting, dropping
## and giving. Built through GameUI._open, so Esc, the mouse and the dim behind it work like every other card.

const UiKit := preload("res://scripts/ui/ui_kit.gd")
const ON := true
const TABS := ["Backpack", "Ranch storage", "Gear"]

static var tab := 0
static var picked := "hands"      # "hands", "bp:<slot>", "store:<item>", "gear:<key>"


static func open(ui: Node) -> void:
	var v: VBoxContainer = ui._open("inventory", Vector2(UiKit.px(880), 0))
	v.add_theme_constant_override("separation", UiKit.px(12))
	var me := Net.my_id()
	# title row: the title with its gold rule, the key chips at the right
	var head := HBoxContainer.new()
	var t := UiKit.title("Your things")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(hint_chip("I", "close"))
	v.add_child(head)
	v.add_child(UiKit.tabs(TABS, tab, func(i: int) -> void:
		tab = i
		picked = "hands" if i == 0 else ""
		open(ui)))
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", UiKit.px(24))
	v.add_child(body)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", UiKit.px(8))
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var card := UiKit.card(18.0)
	card.custom_minimum_size = Vector2(UiKit.px(340), UiKit.px(300))
	body.add_child(card)
	var first: Control = null
	match tab:
		0:
			first = _backpack(ui, left, me)
		1:
			first = _storage(ui, left)
		2:
			first = _gear(ui, left, me)
	_card(ui, card, me)
	var hint := HBoxContainer.new()
	hint.add_theme_constant_override("separation", UiKit.px(18))
	hint.add_child(hint_chip("Q", "hold: the wheel"))
	hint.add_child(hint_chip("Z", "put away"))
	if tab == 0:
		hint.add_child(UiKit.label("Drag a pocket to move it", UiKit.T_TINY, UiKit.INK2))
	v.add_child(hint)
	if first:
		first.call_deferred("grab_focus")


static func _grid() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", UiKit.px(8))
	g.add_theme_constant_override("v_separation", UiKit.px(8))
	return g


static func _pick(ui: Node, id: String) -> void:
	picked = id
	open(ui)


static func _backpack(ui: Node, left: VBoxContainer, me: int) -> Control:
	var held := String(Game.carry.get(me, ""))
	var items := Game.backpack_items(me)
	var cap := Game.backpack_cap(me)
	left.add_child(UiKit.label("In your hands", UiKit.T_SMALL, UiKit.INK2, "bold"))
	var hs := BagSlot.new()
	hs.setup(-1, WheelItems._word_entry(held, true) if held != "" and not held.begins_with("help:") else {}, picked == "hands")
	hs.empty_glyph = "hands"
	hs.chosen.connect(func(_i: int) -> void: _pick(ui, "hands"))
	hs.dropped.connect(func(from: int, _to: int) -> void:
		if from >= 0 and from < Game.backpack_items(me).size():
			WheelItems.take(WheelKeys.local_player(), "bp:" + String(Game.backpack_items(me)[from]))
			picked = "hands")
	left.add_child(hs)
	left.add_child(UiKit.gap(4))
	left.add_child(UiKit.label("Pockets  %d of %d" % [items.size(), cap], UiKit.T_SMALL, UiKit.INK2, "bold"))
	var g := _grid()
	left.add_child(g)
	var first: Control = hs
	for i in 12:
		var s := BagSlot.new()
		var e: Dictionary = WheelItems._word_entry(String(items[i]), false) if i < items.size() else {}
		s.setup(i, e, picked == "bp:%d" % i)
		s.locked = i >= cap
		s.chosen.connect(func(n: int) -> void: _pick(ui, "bp:%d" % n))
		s.dropped.connect(func(from: int, to: int) -> void:
			if from == -1:
				Game.request("stash")   # the hands onto a pocket: put it away
			elif from != to:
				Game.request("social_bp_move", [from, to])
				picked = "bp:%d" % mini(to, Game.backpack_items(me).size() - 1))
		g.add_child(s)
		if s.on:
			first = s
	if cap < 12:
		left.add_child(UiKit.label("Bigger backpacks: Cozy Threads in town.", UiKit.T_TINY, UiKit.INK2))
	return first


static func _storage(ui: Node, left: VBoxContainer) -> Control:
	left.add_child(UiKit.label("Shared by everyone on the ranch", UiKit.T_SMALL, UiKit.INK2, "bold"))
	var keys: Array = []
	for k: Variant in Game.inventory:
		if int(Game.inventory[k]) > 0 and not CombatGear.holdable(String(k)):
			keys.append(String(k))
	keys.sort_custom(func(a: String, b: String) -> bool: return Defs.item_name(a).naturalnocasecmp_to(Defs.item_name(b)) < 0)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(0, UiKit.px(72 * 4))
	left.add_child(sc)
	var g := _grid()
	sc.add_child(g)
	var first: Control = null
	if keys.is_empty():
		left.add_child(UiKit.label("Nothing yet. Shops deliver here.", UiKit.T_BODY, UiKit.INK2))
	for k: String in keys:
		var s := BagSlot.new()
		var pic := k if ItemIcon.picture(k, 64.0) != null else ""
		s.setup(-2, {"name": Defs.item_name(k), "pic": pic, "glyph": ItemIcon.icon_of(k), "count": "x %d" % int(Game.inventory[k])}, picked == "store:" + k)
		s.draggable = false
		s.chosen.connect(func(_n: int) -> void: _pick(ui, "store:" + k))
		g.add_child(s)
		if first == null or s.on:
			first = s
	return first


static func _gear(ui: Node, left: VBoxContainer, me: int) -> Control:
	var first: Control = null
	for part: Array in [["Tools", 1], ["Weapons and toys", 2]]:
		left.add_child(UiKit.label(String(part[0]), UiKit.T_SMALL, UiKit.INK2, "bold"))
		var g := _grid()
		left.add_child(g)
		var list := WheelItems.entries(int(part[1]), me)
		for e: Dictionary in list:
			var s := BagSlot.new()
			s.setup(-2, e, picked == "gear:" + String(e.key))
			s.draggable = false
			var key := String(e.key)
			s.chosen.connect(func(_n: int) -> void: _pick(ui, "gear:" + key))
			g.add_child(s)
			if first == null or s.on:
				first = s
	return first


## The card on the right: the picked thing, one line, its buttons.
static func _card(ui: Node, card: PanelContainer, me: int) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UiKit.px(8))
	card.add_child(v)
	var e: Dictionary = {}
	var line := ""
	var slot := -1
	var held := String(Game.carry.get(me, ""))
	var p := WheelKeys.local_player()
	if picked == "hands":
		if held != "" and not held.begins_with("help:"):
			e = WheelItems._word_entry(held, true)
			line = "In your hands. " + _verb_line(e)
	elif picked.begins_with("bp:"):
		slot = int(picked.substr(3))
		var items := Game.backpack_items(me)
		if slot < items.size():
			e = WheelItems._word_entry(String(items[slot]), false)
			line = "Pocket %d. %s" % [slot + 1, _verb_line(e)]
	elif picked.begins_with("store:"):
		var k := picked.substr(6)
		if int(Game.inventory.get(k, 0)) > 0:
			e = {"name": Defs.item_name(k), "pic": k, "glyph": ItemIcon.icon_of(k), "count": "x %d" % int(Game.inventory[k])}
			line = "%d in the ranch storage. The ranch uses these straight from it (seeds when you plant, feed at the troughs, kits in build mode)." % int(Game.inventory[k])
	elif picked.begins_with("gear:"):
		e = WheelItems.entry_for(picked.substr(5), me)
		if not e.is_empty():
			line = "%s. %s" % [_cap(String(e.state)) if String(e.state) != "" else "The ranch's", _verb_line(e)]
	if e.is_empty():
		v.add_child(UiKit.label("Pick a slot to see what it is.", UiKit.T_BODY, UiKit.INK2))
		return
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UiKit.px(12))
	var big := BagSlot.new()
	big.setup(-2, e, false)
	big.side = 88.0
	big.draggable = false
	big.focus_mode = Control.FOCUS_NONE
	top.add_child(big)
	var nm := UiKit.label(String(e.name), UiKit.T_SECTION, UiKit.INK, "head")
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(nm)
	v.add_child(top)
	var l := UiKit.label(line, UiKit.T_SMALL, UiKit.INK2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(UiKit.px(300), 0)
	v.add_child(l)
	v.add_child(UiKit.gap(4))
	var friend: Player = ItemsCarry.friend_near(p, ItemsExt.REACH_GIVE) if p else null
	var reason := ""
	if picked == "hands":
		var stash_ok := Defs.stashable(held)
		var b := UiKit.button("Put in backpack", func() -> void: Game.request("stash"), "primary")
		b.disabled = not stash_ok
		v.add_child(b)
		v.add_child(UiKit.button("Drop at your feet", func() -> void: Game.request("drop_carry")))
		var gcb := func() -> void:
			if friend:
				Game.request("items_give", [friend.peer_id])
		var gb := UiKit.button("Give to %s" % (Net.player_name(friend.peer_id) if friend else "a friend"), gcb)
		gb.disabled = friend == null
		v.add_child(gb)
		if not stash_ok:
			reason = "Too big for a backpack: carry it, or X sets it down."
		elif friend == null:
			reason = "Give: stand next to a friend."
	elif slot >= 0:
		var word := String(Game.backpack_items(me)[slot])
		var blocked := held != "" and not Defs.stashable(held)
		var use_cb := func() -> void:
			WheelItems.take(p, "bp:" + word)
			picked = "hands"
		var use := UiKit.button("Eat" if String(e.verb) == "eat" else ("Drink" if String(e.verb) == "drink" else "Take in hand"), use_cb, "primary")
		use.disabled = blocked
		v.add_child(use)
		var drop := UiKit.button("Drop at your feet", func() -> void: Game.request("social_bp_drop", [slot]))
		drop.disabled = blocked
		v.add_child(drop)
		var give_cb := func() -> void:
			if friend:
				Game.request("stash_take", [slot])
				Game.request("items_give", [friend.peer_id])
		var give := UiKit.button("Give to a friend", give_cb)
		give.disabled = blocked or friend == null
		v.add_child(give)
		if blocked:
			reason = "Your hands are full: X sets down what you hold."
		elif friend == null:
			reason = "Give: stand next to a friend (hold G on them to trade)."
	elif picked.begins_with("gear:"):
		var gk := picked.substr(5)
		var hold_cb := func() -> void:
			WheelItems.take(p, gk)
			ui._close_panel()
		v.add_child(UiKit.button("Hold it", hold_cb, "primary"))
	if reason != "":
		var r := UiKit.label(reason, UiKit.T_TINY, UiKit.INK2)
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r.custom_minimum_size = Vector2(UiKit.px(300), 0)
		v.add_child(r)


static func _verb_line(e: Dictionary) -> String:
	var bits: Array = []
	if String(e.get("count", "")) != "":
		bits.append(String(e.count))
	if String(e.get("hk", "")) != "" and String(e.get("verb", "")) != "":
		bits.append("%s: %s" % [String(e.hk), String(e.verb)])
	return " - ".join(bits)


static func _cap(t: String) -> String:
	return t.substr(0, 1).to_upper() + t.substr(1) if t != "" else t


## A key chip and its words, close together ("[Q] hold: the wheel").
static func hint_chip(k: String, words: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UiKit.px(6))
	h.add_child(UiKit.key(k))
	var l := UiKit.label(words, UiKit.T_TINY, UiKit.INK2)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	return h
