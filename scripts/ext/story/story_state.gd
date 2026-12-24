class_name StoryState
extends RefCounted
## The story's state and its rules. ONE story per ranch: the host decides, every PC holds a copy that arrives
## through the plug-in board (saved with the game, sent to late joiners with the rest of the state).
## Other packages only ever call StoryExt.note() and StoryExt.open(); everything here is the story's own.

const V := 1

static var ch := 0                 ## chapter being played (count() = the story is finished)
static var step := 0               ## step of that chapter
static var pos: Dictionary = {}    ## part id -> links of its chain already done (this step only)
static var cnt: Dictionary = {}    ## "part:link:need" -> how many, for needs that only count while open
static var tot: Dictionary = {}    ## "kind:tag" -> how many since the ranch began (only what the story asks for)
static var clues: Array = []       ## note ids in the order they were found
static var flags: Dictionary = {}  ## small numbers: how-to pages ("h_saw"), products made ("m_egg"), the mail
static var sold_total := 0         ## cents earned by selling ranch goods, from the first day
static var last_talk := ""         ## "who|key" of the last talk that moved the story (the pause menu can replay it)

## This player only (never sent): the part of a checklist this player is following.
static var focus := ""


static func reset() -> void:
	ch = 0
	step = 0
	pos = {}
	cnt = {}
	tot = {}
	clues = []
	flags = {}
	sold_total = 0
	last_talk = ""
	focus = ""


static func finished() -> bool:
	return ch >= StoryDefs.count()


# ---------------------------------------------------------------- reading the state
## The links that are open right now: rows {part, li, link}. Optional parts are in it too.
static func open_links() -> Array:
	var out: Array = []
	if finished():
		return out
	for part: Dictionary in StoryDefs.parts(ch, step):
		var li := int(pos.get(String(part.id), 0))
		var chain: Array = part.chain
		if li < chain.size():
			out.append({"part": part, "li": li, "link": chain[li]})
	return out


## How many of one need are done.
static func have(part: Dictionary, li: int, ni: int) -> int:
	var need: Dictionary = part.chain[li].needs[ni]
	var kind := String(need.k)
	var n := int(need.n)
	if kind == "sold_total":
		return mini(sold_total, n)
	if StoryDefs.FROM_START.has(kind):
		var sum := 0
		for t: String in String(need.t).split("|"):
			sum += int(tot.get("%s:%s" % [kind, t], 0))
		return mini(sum, n)
	return mini(int(cnt.get("%s:%d:%d" % [part.id, li, ni], 0)), n)


static func haves(part: Dictionary, li: int) -> Array:
	var out: Array = []
	for ni in (part.chain[li].needs as Array).size():
		out.append(have(part, li, ni))
	return out


static func link_done(part: Dictionary, li: int) -> bool:
	var needs: Array = part.chain[li].needs
	for ni in needs.size():
		if not bool(needs[ni].meter) and have(part, li, ni) < int(needs[ni].n):
			return false
	return true


static func part_done(part: Dictionary) -> bool:
	return int(pos.get(String(part.id), 0)) >= (part.chain as Array).size()


## The index of the first need of a link that is still open (-1 = none).
static func first_open_need(part: Dictionary, li: int) -> int:
	var needs: Array = part.chain[li].needs
	for ni in needs.size():
		if not bool(needs[ni].meter) and have(part, li, ni) < int(needs[ni].n):
			return ni
	return -1


## Is a need of this kind and tag waited for right now? (the host checks a friend's request with it)
static func waiting_for(kind: String, tag: String) -> bool:
	for row: Dictionary in open_links():
		var part: Dictionary = row.part
		var needs: Array = (row.link as Dictionary).needs
		for ni in needs.size():
			if String(needs[ni].k) == kind and _tag_fits(String(needs[ni].t), tag) and have(part, int(row.li), ni) < int(needs[ni].n):
				return true
	return false


static func _tag_fits(want: String, tag: String) -> bool:
	return want == "" or want == tag or (want.contains("|") and want.split("|").has(tag))


## Places and features locked by the story: open once the chapter that opens them is finished.
static func is_open(id: String) -> bool:
	if not StoryDefs.LOCKS.has(id) or Game.sandbox:
		return true
	return ch > int(StoryDefs.LOCKS[id])


## How-to pages the ranch has: those of finished chapters and those met along the way.
static func howto_pages() -> Array:
	var out: Array = []
	for id: String in StoryTexts.HOWTO_ORDER:
		var got := flags.has("h_" + id)
		for ci in mini(ch, StoryDefs.count()):
			if (StoryDefs.chapter(ci).howto as Array).has(id):
				got = true
		if got:
			out.append(id)
	return out


## Products the ranch has made or sold so far (for the Prices tab).
static func made() -> Array:
	var out: Array = []
	for key: String in flags:
		if key.begins_with("m_"):
			out.append(key.substr(2))
	return out


# ---------------------------------------------------------------- what happened (host)
static func note(kind: String, tag: String = "", n: int = 1, peer: int = 0) -> void:
	if not Net.is_host() or kind == "" or n <= 0 or kind.length() > 24 or tag.length() > 32:
		return
	var changed := false
	n = mini(n, 100000)
	if kind == "sold":
		var price := int(Defs.ITEMS.get(tag, {}).get("sell", 0))
		if price > 0:
			sold_total = mini(sold_total + price * n, 2000000000)
			changed = true
	if kind in ["sold", "collected", "sawn", "cut"] and Defs.FULL_BEST_SHOP.has(tag) and not flags.has("m_" + tag):
		flags["m_" + tag] = 1
		changed = true
	for key: String in ["%s:%s" % [kind, tag], "%s:" % kind]:
		if StoryDefs.HOWTO_ON.has(key) and not flags.has("h_" + String(StoryDefs.HOWTO_ON[key])):
			flags["h_" + String(StoryDefs.HOWTO_ON[key])] = 1
			changed = true
	if finished() and _wish_note(kind, tag, n):
		changed = true
	if StoryDefs.FROM_START.has(kind):
		var w := StoryDefs.wanted()
		var keys := ["%s:%s" % [kind, tag]]
		if tag != "":
			keys.append("%s:" % kind)
		for key: String in keys:
			if w.has(key):
				tot[key] = mini(int(tot.get(key, 0)) + n, 999999)
				changed = true
	else:
		for row: Dictionary in open_links():
			var part: Dictionary = row.part
			var li := int(row.li)
			var needs: Array = (row.link as Dictionary).needs
			for ni in needs.size():
				if String(needs[ni].k) == kind and _tag_fits(String(needs[ni].t), tag):
					var key := "%s:%d:%d" % [part.id, li, ni]
					var before := int(cnt.get(key, 0))
					if before < int(needs[ni].n):
						cnt[key] = mini(before + n, int(needs[ni].n))
						changed = true
	if changed:
		_settle(peer)
		Game.ext_sync("story")


# ---------------------------------------------------------------- after the ending: Grandpa's wish
## The wish of today as [text, why, spot, kind, tag, n], or [] when there is none (done, or not yet morning).
static func wish() -> Array:
	var i := int(flags.get("wish", 0)) - 1
	return StoryDefs.WISHES[i] if finished() and i >= 0 and i < StoryDefs.WISHES.size() else []


static func _wish_note(kind: String, tag: String, n: int) -> bool:
	var w := wish()
	if w.is_empty() or String(w[3]) != kind or not _tag_fits(String(w[4]), tag):
		return false
	flags["wish_n"] = mini(int(flags.get("wish_n", 0)) + n, int(w[5]))
	if int(flags.wish_n) >= int(w[5]):
		flags["wish"] = 0
		flags["wishes"] = int(flags.get("wishes", 0)) + 1
		Game.wallet += StoryDefs.WISH_PAY
		Game._mark("econ")
		Game._announce("Grandpa's wish is done: +%s. He says thank you. Twice." % Defs.money(StoryDefs.WISH_PAY))
	return true


## Close every link, part, step and chapter that is complete; `who` did the last thing (0 = nobody to name).
static func _settle(who: int) -> void:
	for _guard in 400:
		if finished():
			return
		var all_done := true
		for part: Dictionary in StoryDefs.parts(ch, step):
			var chain: Array = part.chain
			var li := int(pos.get(String(part.id), 0))
			while li < chain.size() and link_done(part, li):
				li += 1
				pos[String(part.id)] = li
				_link_closed(part, li - 1, who)
			if li < chain.size() and not bool(part.opt):
				all_done = false
		if not all_done:
			return
		_next_step()
		who = 0


static func _next_step() -> void:
	step += 1
	pos = {}
	cnt = {}
	focus = ""
	if step >= StoryDefs.steps(ch).size():
		_chapter_closed(ch)
		ch += 1
		step = 0


static func _link_closed(part: Dictionary, li: int, who: int) -> void:
	var link: Dictionary = part.chain[li]
	if link.has("clue"):
		add_clue(String(link.clue))
	if String(link.get("then", "")) == "mail":
		# Pip's van comes by at the next noon
		var now := Game.abs_hours()
		var noon := floorf(now / 24.0) * 24.0 + 12.0
		flags["mail_due"] = noon if noon > now + 0.05 else noon + 24.0
	if who > 0 and li == (part.chain as Array).size() - 1 and Net.players.has(who) and Net.players.size() > 1:
		Game._announce("%s %s." % [Net.player_name(who), String(part.did)])
	print("[story] done: ch%d step%d %s/%d" % [ch, step, part.id, li])


static func _chapter_closed(i: int) -> void:
	if not flags.has("rid"):
		flags["rid"] = 1 + randi() % 999999999   # the ranch's number for the chapter photos (story_photos.gd)
	var purse := int(StoryDefs.PURSE.get(i, 0))
	if i == 7:
		purse += int(flags.get("fine_extras", 0)) * Defs.FULL_TABLE_EXTRA     # the fine extras on the winter table
	if purse > 0:
		Game.wallet += purse
		Game._mark("econ")
	if i == 8 and Game.loan > 0:
		Game.loan = Game.loan / 2      # Wendell's receipt: he has been paying the ranch's taxes
		Game._mark("econ")
	print("[story] chapter %d finished: %s" % [i, String(StoryDefs.chapter(i).title)])


static func add_clue(id: String) -> void:
	if StoryTexts.NOTES.has(id) and not clues.has(id):
		clues.append(id)


## Host, about once a second: things the story does by the clock.
static func tick_host() -> void:
	if not Net.is_host() or not Game.active:
		return
	if flags.has("mail_due") and Game.abs_hours() >= float(flags.mail_due):
		flags.erase("mail_due")
		flags["mail_in"] = 1
		Game._announce("Pip's van stopped at the gate. There is a letter in the mailbox.")
		Game.ext_sync("story")
	if not finished() and waiting_for("lit", "star") and Game.hour() >= 20.0:
		note("lit", "star")
	# the coop's troughs already full when the story asks to fill them (a ranch that begins with them full):
	# that line is done - nobody is stuck in front of a trough with nothing to press
	if FarmExt.ON and FarmHouses.is_fixed("chicken"):
		for k: String in ["fed", "watered"]:
			if waiting_for(k, "coop") and (FarmHouses.fed("chicken", Game.abs_hours()) if k == "fed" else FarmHouses.watered("chicken", Game.abs_hours())):
				note(k, "coop")
	var dog := int(flags.get("dog", 0))
	if dog > 0 and (not Net.players.has(dog) or Game.sleeping.has(dog)):   # Button's friend left or sleeps: he goes home
		flags.erase("dog")
		Game.ext_sync("story")
	if Game.day > 1 and int(flags.get("news_day", 0)) != Game.day and Game.hour() >= 7.0:   # KRNC, once a morning
		flags["news_day"] = Game.day
		Game._announce(StoryTexts.NEWS[mini(ch, StoryTexts.NEWS.size() - 1)])
		Game.ext_sync("story")
	if finished() and int(flags.get("wish_day", 0)) != Game.day and Game.hour() >= 6.0 and Game.hour() < 14.0:   # a wish is a morning thing
		var i := (Game.day * 3 + int(flags.get("wishes", 0))) % StoryDefs.WISHES.size()
		flags["wish_day"] = Game.day
		flags["wish"] = i + 1
		flags["wish_n"] = 0
		Game._announce("Grandpa has a wish today: " + String(StoryDefs.WISHES[i][0]).replace(" {0}", ""))
		Game.ext_sync("story")


# ---------------------------------------------------------------- the owner's panel (host)
## Finish the open step as if everything in it had been done. Returns the line for the panel.
static func skip_step() -> String:
	if not Net.is_host():
		return "Host only."
	if finished():
		return "The story is finished."
	var was := "%s, step %d" % [StoryDefs.tag(ch), step + 1]
	for part: Dictionary in StoryDefs.parts(ch, step):
		var chain: Array = part.chain
		for li in range(int(pos.get(String(part.id), 0)), chain.size()):
			pos[String(part.id)] = li + 1
			_link_closed(part, li, 0)
	_next_step()
	_settle(0)
	Game.ext_sync("story")
	return "Skipped: %s. Now: %s" % [was, now_text()]


## Jump to the start of a chapter (0 to 9; 9 = after the ending). Clues of the chapters before it are added.
static func go_to(chapter_i: int) -> String:
	if not Net.is_host():
		return "Host only."
	chapter_i = clampi(chapter_i, 0, StoryDefs.count())
	ch = chapter_i
	step = 0
	pos = {}
	cnt = {}
	focus = ""
	flags.erase("mail_due")
	clues = []
	for ci in chapter_i:
		for st: Array in StoryDefs.steps(ci):
			for part: Dictionary in st:
				for link: Dictionary in part.chain:
					if link.has("clue"):
						add_clue(String(link.clue))
	Game.ext_sync("story")
	return "Story set to: %s" % now_text()


static func now_text() -> String:
	if finished():
		return "after the ending"
	var rows := open_links()
	if rows.is_empty():
		return StoryDefs.tag(ch)
	return "%s - %s" % [StoryDefs.tag(ch), StoryDefs.line_text(rows[0].link, haves(rows[0].part, int(rows[0].li)))]


# ---------------------------------------------------------------- save, load, late join
static func state() -> Dictionary:
	return {"v": V, "ch": ch, "step": step, "pos": pos.duplicate(), "counts": cnt.duplicate(), "tot": tot.duplicate(),
		"clues": clues.duplicate(), "flags": flags.duplicate(), "sold_total": sold_total, "last_talk": last_talk}


static func _int(v: Variant, lo: int, hi: int, fallback: int) -> int:
	if v is int or v is float:
		if v is float and not is_finite(v):
			return fallback
		return clampi(int(v), lo, hi)
	return fallback


## Never trusted: every type and range is checked; what is not understood is dropped.
static func apply_state(d: Dictionary) -> void:
	var keep_focus := focus
	reset()
	if d.is_empty():
		return
	ch = _int(d.get("ch"), 0, StoryDefs.count(), 0)
	var n_steps := StoryDefs.steps(ch).size()
	step = _int(d.get("step"), 0, maxi(n_steps - 1, 0), 0)
	sold_total = _int(d.get("sold_total"), 0, 2000000000, 0)
	var parts := {}
	for part: Dictionary in StoryDefs.parts(ch, step):
		parts[String(part.id)] = (part.chain as Array).size()
	var pv: Variant = d.get("pos")
	if pv is Dictionary:
		for k: Variant in pv:
			if k is String and parts.has(k):
				pos[k] = _int(pv[k], 0, int(parts[k]), 0)
	var cv: Variant = d.get("counts")
	if cv is Dictionary:
		for k: Variant in cv:
			if k is String and (k as String).length() <= 40 and parts.has((k as String).get_slice(":", 0)) and cnt.size() < 40:
				cnt[k] = _int(cv[k], 0, 999999, 0)
	var tv: Variant = d.get("tot")
	if tv is Dictionary:
		var w := StoryDefs.wanted()
		for k: Variant in tv:
			if k is String and w.has(k):
				tot[k] = _int(tv[k], 0, 999999, 0)
	var cl: Variant = d.get("clues")
	if cl is Array:
		for id: Variant in cl:
			if id is String:
				add_clue(id)
	var fv: Variant = d.get("flags")
	if fv is Dictionary:
		for k: Variant in fv:
			if k is String and (k as String).length() <= 28 and flags.size() < 80 and (fv[k] is int or fv[k] is float) and is_finite(float(fv[k])):
				flags[k] = float(fv[k]) if k == "mail_due" else int(fv[k])
	var lt: Variant = d.get("last_talk")
	if lt is String and (lt as String).length() <= 64 and StoryPeople.PEOPLE.has((lt as String).get_slice("|", 0)) and StoryTexts.TALKS.has((lt as String).get_slice("|", 1)):
		last_talk = lt
	for part: Dictionary in StoryDefs.parts(ch, step):
		if String(part.id) == keep_focus:
			focus = keep_focus
