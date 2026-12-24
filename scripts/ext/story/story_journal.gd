class_name StoryJournal
extends RefCounted
## The journal (J): Story, Chores, Orders, Notes, How-to, Prices. It opens through the game's own card frame
## (game_ui._open), so Esc, the dimmed world, the mouse and the fade behave like every other card; what is
## inside is built here from StoryTheme. Nothing is kept alive while it is closed.
const StoryPhotos := preload("res://scripts/ext/story/story_photos.gd")

const PANEL := "journal"
const TABS: Array[String] = ["Story", "Chores", "Orders", "Notes", "How-to", "Prices"]
const T := preload("res://scripts/ext/story/story_theme.gd")

static var tab := "Story"
static var page := -1          ## chapter shown on the Story tab (-1 = the one being played)
static var note_id := ""
static var howto_id := ""


static func open(ui: Node, to_tab: String = "") -> void:
	if ui == null:
		return
	if to_tab != "" and TABS.has(to_tab):
		tab = to_tab
	var v: VBoxContainer = ui._open(PANEL, Vector2(T.JOURNAL_W, 0))
	var card: Variant = ui.get("card_pc")
	if card is PanelContainer:   # the menu kit's one panel, like the pause menu
		(card as PanelContainer).add_theme_stylebox_override("panel", T.UiKit.panel_box())
	v.add_theme_constant_override("separation", T.GAP)
	var head := HBoxContainer.new()
	v.add_child(head)
	var tt: Control = T.UiKit.title("Ranch journal")
	tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tt)
	var keys := HBoxContainer.new()
	keys.add_theme_constant_override("separation", 6)
	keys.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	keys.add_child(T.key("J"))
	keys.add_child(T.key("Esc"))
	keys.add_child(T.label("close", T.SMALL_SIZE, T.DIM))
	head.add_child(keys)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	v.add_child(tabs)
	for t: String in TABS:
		var b := T.tab(t, t == tab, func() -> void: StoryJournal.open(ui, t))
		b.name = "Tab" + t.replace("-", "")
		tabs.add_child(b)
	var body := MarginContainer.new()
	body.name = "Body"
	body.custom_minimum_size = Vector2(T.JOURNAL_W - 60.0, T.JOURNAL_BODY_H)
	body.add_theme_constant_override("margin_top", 6)
	v.add_child(body)
	match tab:
		"Story": _story(ui, body)
		"Chores": _chores(ui, body)
		"Orders": _orders(body)
		"Notes": _notes(ui, body)
		"How-to": _howto(ui, body)
		"Prices": _prices(body)


# ---------------------------------------------------------------- small builders
static func _two(body: Control, left_w: float) -> Array:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	body.add_child(h)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = left_w
	left.add_theme_constant_override("separation", 8)
	h.add_child(left)
	var line := ColorRect.new()
	line.color = T.RULE
	line.custom_minimum_size = Vector2(2, 0)
	h.add_child(line)
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.add_child(sc)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	sc.add_child(right)
	return [left, right]


static func _caps(text: String) -> Label:
	return T.label(text.to_upper(), 13, T.GOLD.darkened(0.12), T.bold())


static func _empty(text: String, w: float) -> Label:
	var l := T.label(text, T.HAND_SIZE, T.DIM, T.hand(), w)
	return l


## A note lying on the page: paper a shade lighter, Grandpa's handwriting.
static func _paper_note(text: String, w: float, size: int = T.HAND_SIZE) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := T.box(T.PAPER_NOTE, 6, 1, Color(T.INK, 0.25), 14)
	sb.shadow_color = Color(0.16, 0.09, 0.04, 0.16)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 2)
	pc.add_theme_stylebox_override("panel", sb)
	var l := T.label(text, size, T.INK, T.hand(), w)
	l.add_theme_constant_override("line_spacing", -1)
	pc.add_child(l)
	return pc


static func _list_button(text: String, on: bool, cb: Callable) -> Button:
	var b := T.tab(text, on, cb)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_FILL
	b.clip_text = true
	b.add_theme_font_size_override("font_size", 17)
	return b


static func _show_me(ui: Node, cb: Callable) -> Button:
	var b := T.button("Show me", func() -> void:
		cb.call()
		ui._close_panel()
		Events.toast.emit("The gold arrow shows the way."), false, 15)
	b.custom_minimum_size = Vector2(96, 30)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


## The chapter's photo, pinned on the page: a cream border and a thin ink edge.
static func _photo(tex: Texture2D, w: float) -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", T.box(T.PAPER_NOTE, 3, 1, Color(T.INK, 0.5), 7))
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.custom_minimum_size = Vector2(w, w * 9.0 / 16.0)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(r)
	return frame


# ---------------------------------------------------------------- Story
static func _story(ui: Node, body: Control) -> void:
	var now := mini(StoryState.ch, StoryDefs.count())
	var shown := now if page < 0 or page > now else page
	var cols := _two(body, T.JOURNAL_LEFT_W)
	var left: VBoxContainer = cols[0]
	var right: VBoxContainer = cols[1]
	var after := shown >= StoryDefs.count()
	var c := StoryDefs.chapter(shown)
	left.add_child(_caps("After the Star" if after else "Chapter %d" % shown))
	left.add_child(T.label("The porch has two chairs" if after else String(c.title), T.TITLE_SIZE - 4, T.INK, T.hand(), T.JOURNAL_LEFT_W))
	left.add_child(_paper_note(String(StoryTexts.AFTER.hand) if after else String(c.hand) + "\n- B.", T.JOURNAL_LEFT_W - 30.0))
	var photo: Texture2D = StoryPhotos.get_tex(shown) if shown < now else null
	if photo:
		left.add_child(_photo(photo, T.JOURNAL_LEFT_W - 90.0))
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(grow)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 10)
	left.add_child(nav)
	var prev := T.button("<  Earlier", func() -> void:
		StoryJournal.page = shown - 1
		StoryJournal.open(ui))
	prev.disabled = shown <= 0
	prev.modulate.a = 0.35 if prev.disabled else 1.0
	nav.add_child(prev)
	var pl := T.label("Page %d of %d" % [shown + 1, now + 1], T.SMALL_SIZE, T.DIM)
	pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nav.add_child(pl)
	var next := T.button("Later  >", func() -> void:
		StoryJournal.page = shown + 1 if shown + 1 < now else -1
		StoryJournal.open(ui))
	next.disabled = shown >= now
	next.modulate.a = 0.35 if next.disabled else 1.0
	nav.add_child(next)
	# the steps of the chapter
	right.add_child(_caps("What we did" if shown < now else "What to do"))
	if after:
		right.add_child(T.label(String(StoryTexts.AFTER.text) + ". " + String(StoryTexts.AFTER.why), T.BODY_SIZE, T.INK, T.body(), 500.0))
		var w := StoryState.wish()
		if not w.is_empty():
			right.add_child(_caps("Grandpa's wish today"))
			right.add_child(T.label(String(StoryExt.hud().get("text", "")), T.HAND_SIZE, T.INK, T.hand(), 500.0))
			right.add_child(T.label(String(w[1]), T.SMALL_SIZE, T.DIM, T.body(), 500.0))
		var done := int(StoryState.flags.get("wishes", 0))
		if done > 0:
			right.add_child(T.label("Wishes granted so far: %d" % done, T.SMALL_SIZE, T.DIM))
		return
	var steps := StoryDefs.steps(shown)
	for si in steps.size():
		var past := shown < now or si < StoryState.step
		var open_now := shown == now and si == StoryState.step
		if not past and not open_now:
			right.add_child(T.label("...and then we shall see.", T.HAND_SIZE - 2, T.DIM, T.hand()))
			break
		for part: Dictionary in (StoryGuide.shown_parts() if open_now else steps[si]):
			var chain: Array = part.chain
			if past:
				for link: Dictionary in chain:
					right.add_child(_step_row(StoryDefs.line_text(link, _full(link)), "", true, null))
				continue
			var li := int(StoryState.pos.get(String(part.id), 0))
			for k in mini(li, chain.size()):
				right.add_child(_step_row(StoryDefs.line_text(chain[k], _full(chain[k])), "", true, null))
			if li < chain.size() and not StoryGuide.shown_done(part):
				var pid := String(part.id)
				var can_show := StoryDefs.parts(StoryState.ch, StoryState.step).has(part)
				var btn: Button = null
				if can_show and (StoryGuide.target({"part": part, "li": li, "link": chain[li]}).pos as Vector2) != Vector2.INF:
					btn = _show_me(ui, func() -> void: StoryExt.follow(pid))
				var why := String(chain[li].why) + ("  (if you like)" if bool(part.opt) else "")
				right.add_child(_step_row(StoryDefs.line_text(chain[li], StoryState.haves(part, li)), why, false, btn))
				if (chain[li] as Dictionary).has("table"):      # the winter table, the feast: what ranch storage has
					var tid := String(chain[li].table)
					for extras: bool in [false, true]:
						for row: Array in StoryTable.rows(tid, extras):
							var tr := HBoxContainer.new()
							tr.add_theme_constant_override("separation", 8)
							var pad := Control.new()
							pad.custom_minimum_size.x = 28
							tr.add_child(pad)
							tr.add_child(T.Tick.new(int(row[1]) >= int(row[2]), true, 15.0))
							tr.add_child(T.label("%s   %d/%d%s" % [row[0], int(row[1]), int(row[2]), "   (a fine extra: +$150)" if extras else ""], T.SMALL_SIZE + 1, T.DIM if extras else T.INK))
							right.add_child(tr)
			elif li < chain.size():
				right.add_child(_step_row(StoryDefs.line_text(chain[li], _full(chain[li])), "", true, null))
	if shown < now and String(c.get("reward", "")) != "":
		right.add_child(T.rule())
		right.add_child(T.label(String(c.reward), T.SMALL_SIZE + 1, T.DIM, T.body(), 500.0))


static func _full(link: Dictionary) -> Array:
	var out: Array = []
	for need: Dictionary in link.needs:
		out.append(int(need.n))
	return out


static func _step_row(text: String, why: String, done: bool, btn: Button) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var tick := T.Tick.new(done, true, 18.0)
	tick.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tick.custom_minimum_size = Vector2(18, 24)
	h.add_child(tick)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var l := T.label(text, T.BODY_SIZE, Color(T.INK, 0.55) if done else T.INK, T.body() if done else T.bold(), 360.0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(l)
	if why != "":
		var wl := T.label(why, T.SMALL_SIZE, T.DIM, T.body(), 360.0)
		wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(wl)
	if btn:
		h.add_child(btn)
	return h


# ---------------------------------------------------------------- Chores
static func _chores(ui: Node, body: Control) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	body.add_child(v)
	v.add_child(_caps("What the ranch needs today, the most urgent first"))
	var rows := StoryGuide.chores()
	if rows.is_empty():
		v.add_child(_empty("Nothing is waiting. Put the kettle on.", 700.0))
		return
	for row: Dictionary in rows:
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", T.box(Color(T.PAPER2, 0.55), 9, 0, T.INK, 8))
		v.add_child(pc)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		pc.add_child(h)
		var dot := T.label("●", 14, T.GOLD if int(row.get("urgent", 0)) >= 2 else Color(T.INK, 0.3))
		h.add_child(dot)
		var tl := T.label(String(row.title), T.BODY_SIZE, T.INK, T.bold())
		tl.custom_minimum_size.x = 250
		h.add_child(tl)
		var dl := T.label(String(row.desc), T.SMALL_SIZE + 1, T.DIM)
		dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dl.clip_text = true
		dl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		h.add_child(dl)
		var at: Vector2 = row.pos
		var title := String(row.title)
		var id := String(row.id)
		h.add_child(_show_me(ui, func() -> void: NavExt.track(title, at, "chore_" + id)))


# ---------------------------------------------------------------- Orders
static func _orders(body: Control) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	body.add_child(v)
	v.add_child(_caps("Who wants what, what it pays, by when"))
	var rows: Array = []
	var st: Dictionary = OrdersExt.state() if OrdersExt.ON else {}
	var rv: Variant = st.get("rows", [])
	if rv is Array:
		for r: Variant in rv:
			if r is Dictionary and String((r as Dictionary).get("state", "open")) == "open":
				rows.append(r)
	if StoryState.clues.has("juniper_order") and StoryState.ch <= 2:
		rows.push_front({"who": "Chef Juniper", "text": "12 eggs", "pay": Defs.FULL_EGG_ORDER, "by": "any day, at the diner's back door"})
	if rows.is_empty():
		var why := "No open orders. New ones are pinned up every morning at the post office."
		if not StoryState.is_open("order_board"):
			why = "The order board at the post office opens once your first eggs are sold."
		v.add_child(_empty(why, 700.0))
		return
	for r: Dictionary in rows:
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", T.box(Color(T.PAPER2, 0.55), 9, 0, T.INK, 8))
		v.add_child(pc)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		pc.add_child(h)
		var who := T.label(String(r.get("who", "Somebody")), T.BODY_SIZE, T.INK, T.bold())
		who.custom_minimum_size.x = 200
		h.add_child(who)
		var what := String(r.get("text", ""))
		if what == "" and r.get("wants") is Dictionary:
			var bits: Array[String] = []
			for item: Variant in (r.wants as Dictionary):
				bits.append("%d x %s" % [int(r.wants[item]), Defs.item_name(String(item))])
			what = ", ".join(bits)
		var wl := T.label(what, T.BODY_SIZE, T.INK)
		wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(wl)
		var by := String(r.get("by", ""))
		if by == "" and r.has("by_day"):
			by = "by day %d, %02d:00" % [int(r.by_day), int(r.get("by_hour", 18))]
		h.add_child(T.label(by, T.SMALL_SIZE + 1, T.DIM))
		h.add_child(T.label(Defs.money(int(r.get("pay", 0))), T.BODY_SIZE, T.INK, T.bold()))


# ---------------------------------------------------------------- Notes
static func _notes(ui: Node, body: Control) -> void:
	if StoryState.clues.is_empty():
		body.add_child(_empty("Nothing yet. Letters and clues you find are kept here to read again.", 700.0))
		return
	if not StoryState.clues.has(note_id):
		note_id = String(StoryState.clues[StoryState.clues.size() - 1])
	var cols := _two(body, 280.0)
	var left: VBoxContainer = cols[0]
	var right: VBoxContainer = cols[1]
	left.add_theme_constant_override("separation", 4)
	left.add_child(_caps("Found so far"))
	for id: Variant in StoryState.clues:
		var cid := String(id)
		left.add_child(_list_button(String(StoryTexts.note(cid).get("title", cid)), cid == note_id, func() -> void:
			StoryJournal.note_id = cid
			StoryJournal.open(ui)))
	var n := StoryTexts.note(note_id)
	right.add_child(T.label(String(n.get("title", "")), T.HEAD_SIZE + 2, T.INK, T.hand()))
	right.add_child(T.label(String(n.get("from", "")), T.SMALL_SIZE, T.DIM))
	right.add_child(_paper_note(String(n.get("body", "")), 560.0, T.HAND_SIZE - 2))


# ---------------------------------------------------------------- How-to
static func _howto(ui: Node, body: Control) -> void:
	var pages := StoryState.howto_pages()
	if pages.is_empty():
		body.add_child(_empty("A page appears here the first time you meet something new. Four lines each, no more.", 700.0))
		return
	if not pages.has(howto_id):
		howto_id = String(pages[pages.size() - 1])
	var cols := _two(body, 220.0)
	var left: VBoxContainer = cols[0]
	var right: VBoxContainer = cols[1]
	left.add_theme_constant_override("separation", 4)
	left.add_child(_caps("Pages"))
	for id: Variant in pages:
		var hid := String(id)
		left.add_child(_list_button(String(StoryTexts.HOWTO[hid].title), hid == howto_id, func() -> void:
			StoryJournal.howto_id = hid
			StoryJournal.open(ui)))
	var pg: Dictionary = StoryTexts.HOWTO[howto_id]
	right.add_child(T.label(String(pg.title), T.HEAD_SIZE + 2, T.INK, T.hand()))
	right.add_child(T.rule(T.GOLD, 2.0))
	var lines: Array = pg.lines
	for i in lines.size():
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		right.add_child(h)
		var num := T.label("%d" % (i + 1), T.HEAD_SIZE, T.GOLD.darkened(0.1), T.hand())
		num.custom_minimum_size.x = 26
		num.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		h.add_child(num)
		var l := T.label(String(lines[i]), T.BODY_SIZE + 1, T.INK, T.body(), 560.0)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(l)


# ---------------------------------------------------------------- Prices
static func _prices(body: Control) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	body.add_child(v)
	v.add_child(_caps("Everything the ranch has made so far, and the shop that pays full price"))
	var items: Array = StoryState.made()
	for item: Variant in Game.inventory:
		var id := String(item)
		if int(Game.inventory[item]) > 0 and Defs.FULL_BEST_SHOP.has(id) and not items.has(id):
			items.append(id)
	if items.is_empty():
		v.add_child(_empty("Nothing yet. Eggs come first: Chef Juniper at the Jingle Diner pays best for them.", 700.0))
		return
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var g := GridContainer.new()
	g.columns = 4
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 7)
	sc.add_child(g)
	for head: String in ["Product", "Sells for", "Best shop", "In storage"]:
		g.add_child(T.label(head, T.SMALL_SIZE, T.DIM, T.bold()))
	items.sort()
	for item: Variant in items:
		var id := String(item)
		var nl := T.label(Defs.item_name(id), T.BODY_SIZE, T.INK, T.bold())
		nl.custom_minimum_size.x = 260
		g.add_child(nl)
		g.add_child(T.label(Defs.money(int(Defs.ITEMS.get(id, {}).get("sell", 0))) + " each", T.BODY_SIZE, T.INK))
		var shops: Array = Defs.FULL_BEST_SHOP.get(id, [])
		var sl := T.label(StoryGuide.shop_name(String(shops[0])) if not shops.is_empty() else "any shop", T.BODY_SIZE, T.INK)
		sl.custom_minimum_size.x = 260
		g.add_child(sl)
		g.add_child(T.label(str(int(Game.inventory.get(id, 0))), T.BODY_SIZE, T.DIM))


# ---------------------------------------------------------------- one note as its own card (letters, clues)
static func note_card(ui: Node, panel: String, id: String, button: String) -> VBoxContainer:
	var n := StoryTexts.note(id)
	if ui == null or n.is_empty():
		return null
	var v: VBoxContainer = ui._open(panel, Vector2(720, 0))
	var card: Variant = ui.get("card_pc")
	if card is PanelContainer:
		(card as PanelContainer).add_theme_stylebox_override("panel", T.UiKit.panel_box())
	v.add_theme_constant_override("separation", T.GAP)
	v.add_child(T.UiKit.title(String(n.title)))
	v.add_child(T.label(String(n.get("from", "")), T.SMALL_SIZE, T.DIM))
	v.add_child(_paper_note(String(n.body), 640.0, T.HAND_SIZE))
	var b := T.button(button, func() -> void: ui._close_panel(), true, 18)
	b.custom_minimum_size.y = 42
	v.add_child(b)
	b.grab_focus.call_deferred()
	return v
