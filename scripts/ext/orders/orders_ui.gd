class_name OrdersUi
extends CanvasLayer
## The paper receipt after a sale and the order board's page (orders package). Calm ranch-journal paper,
## ink, one gold accent (scripts/ui/ui_kit.gd). The receipt slides in at the right and goes by itself; the
## board is a page with two tabs: Orders (deliver here) and Today's prices.

const UiKit := preload("res://scripts/ui/ui_kit.gd")

var _slip: PanelContainer
var _slip_t := 0.0
var _page: PanelContainer
var _page_body: VBoxContainer
var _tab := 0


func _ready() -> void:
	layer = 7


func _process(delta: float) -> void:
	if _slip and is_instance_valid(_slip):
		_slip_t -= delta
		if _slip_t <= 0.0:
			_slip.queue_free()
			_slip = null
	if _page and is_instance_valid(_page) and _page.visible:
		var me := get_tree().get_first_node_in_group("local_player") as Node3D
		if me and OrdersNet.inst and OrdersNet.inst.board_pos.is_finite() and me.global_position.distance_to(OrdersNet.inst.board_pos) > 8.0 and OrdersNet.inst.vehicle_at(OrdersNet.inst.board_pos) == "":
			close_board()


func _unhandled_input(event: InputEvent) -> void:
	if _page and is_instance_valid(_page) and _page.visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact")):
		close_board()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ the receipt

func show_receipt(shop: String, lines: Array, total: int, foot: String, day: int, hour: float) -> void:
	if _slip and is_instance_valid(_slip):
		_slip.queue_free()
	_slip = PanelContainer.new()
	var sb := UiKit.box(UiKit.CREAM, UiKit.LINE, 1, UiKit.px(4), UiKit.px(20), UiKit.px(16))
	sb.shadow_color = Color(0, 0, 0, 0.18)
	sb.shadow_size = UiKit.px(8)
	_slip.add_theme_stylebox_override("panel", sb)
	_slip.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_slip.offset_left = -UiKit.px(410)
	_slip.offset_right = -UiKit.px(30)
	_slip.offset_top = -UiKit.px(220)
	_slip.grow_vertical = Control.GROW_DIRECTION_END
	_slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_slip)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UiKit.px(4))
	_slip.add_child(v)
	var t := UiKit.label(shop, UiKit.T_SECTION, UiKit.INK, "head")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var hh := int(hour)
	var d := UiKit.label("RECEIPT  ·  day %d, %d:%02d" % [day, hh, int((hour - float(hh)) * 60.0)], UiKit.T_TINY, UiKit.INK2)
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(d)
	v.add_child(UiKit.rule())
	for ln: Variant in lines:
		var a := ln as Array
		if a == null or a.size() < 4:
			continue
		var row := HBoxContainer.new()
		var left := UiKit.label(String(a[0]) + ((("  @ %s" % Defs.money(int(a[1])))) if int(a[1]) > 0 else ""), UiKit.T_SMALL, UiKit.INK)
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		left.custom_minimum_size = Vector2(UiKit.px(250), 0)
		row.add_child(left)
		if bool(a[3]):
			row.add_child(UiKit.label("special ", UiKit.T_TINY, UiKit.GOLD_DARK, "bold"))
		if int(a[2]) > 0:
			row.add_child(UiKit.label(Defs.money(int(a[2])), UiKit.T_SMALL, UiKit.INK, "bold"))
		v.add_child(row)
	v.add_child(UiKit.rule())
	var tot := HBoxContainer.new()
	var tl := UiKit.label("Total", UiKit.T_BODY, UiKit.INK, "bold")
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tot.add_child(tl)
	tot.add_child(UiKit.label(Defs.money(total), UiKit.T_SECTION, UiKit.GOLD_DARK, "head"))
	v.add_child(tot)
	if foot != "":
		var f := UiKit.label(foot, UiKit.T_TINY, UiKit.INK2)
		f.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		f.custom_minimum_size = Vector2(UiKit.px(330), 0)
		v.add_child(f)
	_slip_t = 9.0
	_slip.modulate.a = 0.0
	var tw := _slip.create_tween()
	tw.tween_property(_slip, "modulate:a", 1.0, 0.25)


# ------------------------------------------------------------------ the order board's page

func open_board() -> void:
	if _page == null or not is_instance_valid(_page):
		_page = PanelContainer.new()
		_page.add_theme_stylebox_override("panel", UiKit.panel_box())
		_page.set_anchors_preset(Control.PRESET_CENTER)
		_page.offset_left = -UiKit.px(360)
		_page.offset_right = UiKit.px(360)
		_page.offset_top = -UiKit.px(270)
		_page.offset_bottom = UiKit.px(270)
		add_child(_page)
		var outer := VBoxContainer.new()
		outer.add_theme_constant_override("separation", UiKit.px(8))
		_page.add_child(outer)
		outer.add_child(UiKit.title("Order board"))
		outer.add_child(UiKit.tabs(["Orders", "Today's prices"], _tab, func(i: int) -> void:
			_tab = i
			_fill()))
		var sc := ScrollContainer.new()
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.custom_minimum_size = Vector2(0, UiKit.px(380))
		outer.add_child(sc)
		_page_body = VBoxContainer.new()
		_page_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_page_body.add_theme_constant_override("separation", UiKit.px(8))
		sc.add_child(_page_body)
		outer.add_child(UiKit.key_row(["E", "Esc"], "close"))
		if not Game.ext_changed.is_connected(_on_ext):
			Game.ext_changed.connect(_on_ext)
	_page.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_fill()


func close_board() -> void:
	if _page and is_instance_valid(_page):
		_page.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func board_open() -> bool:
	return _page != null and is_instance_valid(_page) and _page.visible


func _on_ext(seat: String) -> void:
	if seat == "orders" and board_open():
		_fill()


func _fill() -> void:
	if _page_body == null:
		return
	for c in _page_body.get_children():
		c.queue_free()
	if _tab == 1:
		_fill_prices()
		return
	var any := false
	for r: Variant in OrdersExt.rows:
		var row := r as Dictionary
		if String(row.get("state", "")) != "open":
			continue
		any = true
		var card := UiKit.card(14.0)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", UiKit.px(12))
		card.add_child(h)
		var left := VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.add_child(UiKit.label(String(row.get("who", "")), UiKit.T_BODY, UiKit.INK, "bold"))
		var wants := UiKit.label("wants " + OrdersData.goods_text(row.get("wants", {})), UiKit.T_BODY, UiKit.INK)
		wants.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		left.add_child(wants)
		var got: Dictionary = row.get("got", {})
		var by := "by day %d" % int(row.get("by_day", 0))
		if not got.is_empty():
			by += "   ·   %s delivered" % OrdersData.goods_text(got)
		left.add_child(UiKit.label(by, UiKit.T_SMALL, UiKit.INK2))
		h.add_child(left)
		var right := VBoxContainer.new()
		right.add_child(UiKit.label(Defs.money(int(row.get("pay", 0))), UiKit.T_SECTION, UiKit.GOLD_DARK, "head"))
		var id := int(row.get("id", 0))
		right.add_child(UiKit.button("Deliver", func() -> void: Game.request("orders_deliver", [id])))   # --- art seat --- one gold per screen: the pay is gold already
		h.add_child(right)
		_page_body.add_child(card)
	if not any:
		var t := "No orders yet. Sell your first eggs, milk or wool at a buying door, and people will start asking." if OrdersExt.made.is_empty() else "All orders are filled. New ones are pinned up every morning."
		var l := UiKit.label(t, UiKit.T_BODY, UiKit.INK2)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_page_body.add_child(l)
	_page_body.add_child(UiKit.label("Orders pay 25 to 50 percent over the shop price. Bring the goods here in your hands, backpack or vehicle; extra goods are bought at the shop price. Filled so far: %d." % OrdersExt.filled, UiKit.T_SMALL, UiKit.INK2))
	(_page_body.get_child(_page_body.get_child_count() - 1) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _fill_prices() -> void:
	var sp := OrdersData.specials(Game.day)
	var head := UiKit.label("Specials today: the diner pays 1.5 times for %s, The Honest Cut for %s." % [Defs.plural_name(String(sp.get("diner", "egg"))).to_lower(), Defs.plural_name(String(sp.get("butcher", "meat_pork"))).to_lower()], UiKit.T_BODY, UiKit.GOLD_DARK, "bold")
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_page_body.add_child(head)
	var mk := OrdersData.market_kinds(Game.day)
	var mk2 := OrdersData.market_kinds(Game.day + 1)
	if not mk.is_empty() or not mk2.is_empty():
		var names: Array = []
		for k: Variant in (mk if not mk.is_empty() else mk2):
			names.append(Defs.plural_name(String(k)).to_lower())
		var ml := UiKit.label(("Market day today: every buying door pays double for %s." if not mk.is_empty() else "Tomorrow is market day: every buying door pays double for %s.") % " and ".join(names), UiKit.T_BODY, UiKit.GOOD, "bold")
		ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_page_body.add_child(ml)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", UiKit.px(18))
	grid.add_theme_constant_override("v_separation", UiKit.px(2))
	for r: Variant in OrdersData.price_rows(Game.day):
		var row := r as Dictionary
		var n := UiKit.label(String(row.name), UiKit.T_SMALL, UiKit.INK, "bold" if bool(row.special) else "body")
		n.custom_minimum_size = Vector2(UiKit.px(200), 0)
		grid.add_child(n)
		grid.add_child(UiKit.label(Defs.money(int(row.price)) + ("  special" if bool(row.special) else ""), UiKit.T_SMALL, UiKit.GOLD_DARK if bool(row.special) else UiKit.INK))
		grid.add_child(UiKit.label(", ".join(row.shops), UiKit.T_SMALL, UiKit.INK2))
	_page_body.add_child(grid)
