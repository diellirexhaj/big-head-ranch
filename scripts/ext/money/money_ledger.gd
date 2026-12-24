class_name MoneyLedger
extends RefCounted
## The Snowcap Savings card looks like the bank's own passbook: a deep green cover band with the name in
## gold and a round stamped seal, a cream ledger page with ruled lines, balances as ledger rows with the
## numbers on the right, and tabs like ledger dividers (Savings, Loan, History). It still uses the game's
## card underneath (dimmed world, Esc closes, mouse, gamepad focus), only the look is the bank's own.

const GREEN := Color("#24453a")
const GREEN_SOFT := Color("#3d6656")
const PAGE := Color("#f4ecd6")
const PAGE_DARK := Color("#e6dbbf")
const RULE := Color(0.24, 0.40, 0.34, 0.22)
const INK := Color("#2b2a24")
const DIM := Color("#6f6a58")
const GOLD := Color("#d9a640")
const TITLE_FONT := "res://assets/fonts/mountainsofchristmas/MountainsofChristmas-Bold.ttf"
const TABS: Array[String] = ["Savings", "Loan", "History"]

static var tab := "Savings"


static func open(tree: SceneTree) -> void:
	var gui := tree.get_first_node_in_group("game_ui")
	if gui == null or not gui.has_method("_open"):
		return
	var v: VBoxContainer = gui._open(MoneyDesk.PANEL, Vector2(620, 0))
	v.add_theme_constant_override("separation", 6)
	_restyle_card(v)
	v.add_child(_cover())
	v.add_child(_tabs(tree))
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 0)
	v.add_child(page)
	match tab:
		"Loan":
			_loan_page(page, v)
		"History":
			_history_page(page)
		_:
			_savings_page(page, v)
	var close := _btn("Close (Esc)", Callable(gui, "_close_panel"))
	v.add_child(close)


## The game's card frame becomes a ledger page: cream paper, a deep green edge, square-ish corners.
static func _restyle_card(v: Control) -> void:
	var n: Node = v
	for i in 6:
		n = n.get_parent()
		if n == null:
			return
		if n is PanelContainer:
			var sb := StyleBoxFlat.new()
			sb.bg_color = PAGE
			sb.border_color = GREEN
			sb.set_border_width_all(3)
			sb.border_width_left = 10   # the passbook's spine
			sb.set_corner_radius_all(4)
			sb.content_margin_left = 30
			sb.content_margin_right = 24
			sb.content_margin_top = 18
			sb.content_margin_bottom = 18
			sb.shadow_color = Color(0, 0, 0, 0.35)
			sb.shadow_size = 10
			(n as PanelContainer).add_theme_stylebox_override("panel", sb)
			return


## Deep green cover band: gold name in the title lettering, a small line under it, the round seal.
static func _cover() -> Control:
	var band := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = GREEN
	sb.set_corner_radius_all(3)
	sb.border_color = GOLD
	sb.border_width_bottom = 3
	sb.content_margin_left = 18
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	band.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	band.add_child(row)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var t := Label.new()
	t.text = MoneyExt.BANK.to_upper()
	if ResourceLoader.exists(TITLE_FONT):
		t.add_theme_font_override("font", load(TITLE_FONT))
	t.add_theme_font_size_override("font_size", 38)
	t.add_theme_color_override("font_color", GOLD)
	t.add_theme_color_override("font_outline_color", Color("#14261f"))
	t.add_theme_constant_override("outline_size", 6)
	col.add_child(t)
	var s := Label.new()
	s.text = "Ranch passbook  ·  savings & small loans"
	s.add_theme_font_size_override("font_size", 16)
	s.add_theme_color_override("font_color", Color("#e9dfc4"))
	col.add_child(s)
	row.add_child(_seal())
	return band


## A round stamped seal drawn in code: double gold ring, a six-armed snowflake, little dots around.
static func _seal() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(76, 76)
	c.rotation = -0.18
	c.pivot_offset = Vector2(38, 38)
	c.draw.connect(func() -> void:
		var m := Vector2(38, 38)
		c.draw_circle(m, 34.0, Color(GOLD, 0.16))
		c.draw_arc(m, 34.0, 0.0, TAU, 48, GOLD, 2.5, true)
		c.draw_arc(m, 27.0, 0.0, TAU, 48, GOLD, 1.5, true)
		for i in 16:
			var a := TAU * float(i) / 16.0
			c.draw_circle(m + Vector2(cos(a), sin(a)) * 30.5, 1.3, GOLD)
		for i in 6:
			var a := TAU * float(i) / 6.0 - PI * 0.5
			var d := Vector2(cos(a), sin(a))
			c.draw_line(m, m + d * 19.0, GOLD, 2.4, true)
			var n := Vector2(-d.y, d.x)
			c.draw_line(m + d * 11.0, m + d * 15.0 + n * 5.0, GOLD, 1.8, true)
			c.draw_line(m + d * 11.0, m + d * 15.0 - n * 5.0, GOLD, 1.8, true)
		c.draw_circle(m, 3.5, GOLD))
	return c


## Ledger dividers: the open tab is the page colour and joins the page, the others are darker card.
static func _tabs(tree: SceneTree) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	for t: String in TABS:
		var b := Button.new()
		b.text = t
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(130, 40)
		var on := t == tab
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = PAGE_DARK if on else GREEN_SOFT
			if state == "hover" and not on:
				sb.bg_color = GREEN_SOFT.lightened(0.12)
			if state == "focus":
				sb.draw_center = false
				sb.border_color = GOLD
				sb.set_border_width_all(2)
			else:
				sb.border_color = GREEN
				sb.border_width_top = 2
				sb.border_width_left = 2
				sb.border_width_right = 2
				sb.border_width_bottom = 3 if on else 0
				if on:
					sb.border_color = GREEN
			sb.corner_radius_top_left = 8
			sb.corner_radius_top_right = 8
			sb.content_margin_left = 14
			sb.content_margin_right = 14
			b.add_theme_stylebox_override(state, sb)
		var fc := INK if on else Color("#f1e8cf")
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, fc)
		b.add_theme_font_size_override("font_size", 19)
		var tt: String = t
		b.pressed.connect(func() -> void:
			tab = tt
			open(tree))
		row.add_child(b)
	return row


# ------------------------------------------------------------------------------ pages
static func _savings_page(page: VBoxContainer, v: VBoxContainer) -> void:
	page.add_child(_row("Ranch wallet", Defs.money(Game.wallet)))
	page.add_child(_row("Savings balance", Defs.money(MoneyExt.savings), true))
	page.add_child(_row("Interest every morning", "%.2f %%  (at most %s)" % [MoneyExt.INTEREST_BP / 100.0, Defs.money(MoneyExt.INTEREST_CAP)]))
	page.add_child(_row("Next morning's interest", "+" + MoneyDesk._cents(MoneyExt.interest_for(MoneyExt.savings))))
	page.add_child(_note("Everyone on the ranch shares this account. Interest is paid when the ranch wakes up."))
	v.add_child(_caption("Pay in"))
	var dep := _btn_row()
	for amt: int in [10000, 100000]:
		var a: int = amt
		var b := _btn(Defs.money(a), func() -> void: Game.request("money_deposit", [a]))
		b.disabled = Game.wallet < a
		dep.add_child(b)
	var all_in := clampi(Game.wallet, 0, MoneyExt.MAX_SAVINGS - MoneyExt.savings)
	var ball := _btn("All (%s)" % Defs.money(all_in), func() -> void: Game.request("money_deposit", [all_in]))
	ball.disabled = all_in < 1
	dep.add_child(ball)
	v.add_child(dep)
	v.add_child(_caption("Draw out"))
	var wd := _btn_row()
	for amt: int in [10000, 100000]:
		var a: int = amt
		var b := _btn(Defs.money(a), func() -> void: Game.request("money_withdraw", [a]))
		b.disabled = MoneyExt.savings < a
		wd.add_child(b)
	var sv := MoneyExt.savings
	var wall := _btn("All (%s)" % Defs.money(sv), func() -> void: Game.request("money_withdraw", [sv]))
	wall.disabled = sv < 1
	wd.add_child(wall)
	v.add_child(wd)


static func _loan_page(page: VBoxContainer, v: VBoxContainer) -> void:
	if MoneyExt.owed <= 0:
		page.add_child(_row("Small loan owed", Defs.money(0)))
		page.add_child(_row("Fee", "%d %% of the loan" % MoneyExt.LOAN_FEE_PCT))
		page.add_child(_row("Paid back over", "%d mornings" % MoneyExt.LOAN_DAYS))
	else:
		page.add_child(_row("Small loan owed", Defs.money(MoneyExt.owed), true))
		page.add_child(_row("Taken every morning", Defs.money(MoneyExt.daily)))
		page.add_child(_row("Mornings left", str((MoneyExt.owed + MoneyExt.daily - 1) / maxi(MoneyExt.daily, 1))))
	page.add_child(_row("Grandpa's ranch loan", Defs.money(maxi(Game.loan, 0))))
	page.add_child(_note("The morning payment comes from the ranch wallet first, then from savings. One small loan at a time. Grandpa's big loan is paid at Old Town Savings Bank."))
	if MoneyExt.owed <= 0:
		v.add_child(_caption("Borrow"))
		var lr := _btn_row()
		for amt: int in MoneyExt.LOAN_STEPS:
			var a: int = amt
			lr.add_child(_btn("%s" % Defs.money(a), func() -> void: Game.request("money_borrow", [a])))
		v.add_child(lr)
	else:
		v.add_child(_caption("Pay back early"))
		var ow := MoneyExt.owed
		var r := _btn_row()
		var pay := _btn("Pay it all now (%s)" % Defs.money(ow), func() -> void: Game.request("money_repay", [ow]))
		pay.disabled = Game.wallet < ow
		r.add_child(pay)
		v.add_child(r)


static func _history_page(page: VBoxContainer) -> void:
	if MoneyExt.history.is_empty():
		page.add_child(_row("No entries yet", ""))
		page.add_child(_note("Every deposit, withdrawal, interest payment and loan is written here."))
		return
	var rows := MoneyExt.history.duplicate()
	rows.reverse()
	for r: Array in rows:
		var k := String(r[0 + 1])
		var sign := "-" if k in ["wd", "pay", "miss"] else "+"
		if k == "miss":
			sign = ""
		page.add_child(_row("Day %d   %s" % [int(r[0]), MoneyDesk._kind_text(k)], "%s%s" % [sign, Defs.money(int(r[2]))]))
	page.add_child(_note("The last %d entries of the ranch passbook." % MoneyExt.LOG_KEEP))


# ------------------------------------------------------------------------------ pieces
## One ledger line: words on the left, the figure on the right, a faint rule under it.
static func _row(words: String, figure: String, strong: bool = false) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var h := HBoxContainer.new()
	h.custom_minimum_size.y = 36
	var l := Label.new()
	l.text = words
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	l.add_theme_font_size_override("font_size", 19)
	l.add_theme_color_override("font_color", INK)
	h.add_child(l)
	var f := Label.new()
	f.text = figure
	f.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	f.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	f.add_theme_font_size_override("font_size", 24 if strong else 19)
	f.add_theme_color_override("font_color", GREEN if strong else INK)
	h.add_child(f)
	box.add_child(h)
	var rule := ColorRect.new()
	rule.color = GOLD if strong else RULE
	rule.custom_minimum_size = Vector2(0, 2 if strong else 1)
	box.add_child(rule)
	return box


static func _note(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(560, 0)
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", DIM)
	return l


static func _caption(text: String) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", GREEN_SOFT)
	return l


static func _btn_row() -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 8)
	return r


## A bank button: cream with a green edge, gold edge when focused, faint when it cannot be used.
static func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(110, 42)
	b.pressed.connect(cb)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = {"normal": PAGE, "hover": Color("#efe5ca"), "pressed": Color("#e2d4b0"), "focus": PAGE, "disabled": PAGE}[state]
		sb.border_color = Color(GOLD, 0.35) if state == "disabled" else GOLD
		sb.set_border_width_all(1)
		sb.border_width_bottom = 1 if state == "pressed" else 3   # a ledger rule under each entry; pressed sinks in
		sb.set_corner_radius_all(2)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		if state == "pressed":
			sb.content_margin_top = 2
		if state == "focus":
			sb.draw_center = false
			sb.border_color = GREEN
			sb.set_border_width_all(2)
		b.add_theme_stylebox_override(state, sb)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, INK)
	b.add_theme_color_override("font_disabled_color", Color(GREEN, 0.4))
	b.add_theme_font_size_override("font_size", 19)
	return b
