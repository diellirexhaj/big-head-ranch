class_name StoryExt
extends RefCounted
## Feature seat "story": the story in nine chapters, the objective line, the journal, talk cards
## (docs/full/GAME_DESIGN.md, sections 5 and 14, and the contract in 18.4).
## Files: scripts/ext/story/ - story_defs.gd (chapters and steps as data), story_texts.gd (every other word),
## story_state.gd (the rules, host), story_guide.gd (targets, objective line, pins, chores), story_hud.gd
## (play screen), story_journal.gd (J), story_talk.gd (talk cards), story_people.gd (the valley's people),
## story_theme.gd (the look, in one place), story_shots.gd (picture tour and two-PC check).
## Request names of this seat start with "story_"; picture tours with "ext_story".
##
## What the other packages do: call StoryExt.note() on the host whenever one of the things in the table of
## 18.4 happens, and ask StoryExt.open() before unlocking a story-locked place. Nothing else.
## Extra kinds this seat understands beside the table (all optional):
##   note("brought", <repair id>, n)  planks added to a repair: the line then shows (2/6)
##   note("planted")                  something was planted in a field bed (the optional line of chapter 3)
##   note("packed", "winter_table")   the Goldpine crate is packed (chapter 6)
##   note("gave", "venison")          Hattie got her four cuts (the story sends it itself from the talk)
##   note("lit", "star")              the Star is alight (the story sends it itself at 20:00)

## false = the game behaves exactly as if this feature did not exist.
const ON := true

const REACH_R := 7.0          ## "walk up to...": this close counts
const REACH_SLACK := 14.0     ## what the host adds when it checks a friend (positions arrive a moment late)

## The play-screen node of this PC's world (null without a world).
static var hud_node: StoryHud = null


# ------------------------------------------------------------------ the contract (18.4)

## Tell the story that something happened (kind and tag from the table in 18.4, for example
## note("repair", "cabin_roof") or note("sold", "egg", 12, peer)); the story decides whether a step moves.
## Host only (calls on other PCs are ignored). Never fails, never blocks, costs next to nothing when no step
## is waiting for it - call it every time the thing happens.
static func note(kind: String, tag: String = "", n: int = 1, peer: int = 0) -> void:
	if ON:
		StoryState.note(kind, tag, n, peer)


## Is a place or feature of the story unlocked yet? Ids: "town_pins", "order_board", "sawmill", "big_animals",
## "trailers", "hunting", "butcher", "hb_gate", "airfield", "plane", "flying", "air_freight", "hide_road_gate",
## "starfall", "star_lit". Any PC. Every other id, and everything in a sandbox game, is open.
static func open(id: String) -> bool:
	return StoryState.is_open(id) if ON else true


## The story's map pins: rows {id, title, pos (Vector2 x,z), kind ("story" / "chore" / "order")}. Any PC.
static func pins() -> Array:
	return StoryGuide.pins() if ON and Game.active else []


## The objective line for this player: {chapter, text, why, checklist ([[text, done], ...]), target (Vector3),
## title, part}; {} when nothing is to be shown. Any PC.
static func hud() -> Dictionary:
	return StoryGuide.hud() if ON else {}


# ------------------------------------------------------------------ what this player can do
static func _ui() -> Node:
	var t := Engine.get_main_loop() as SceneTree
	return t.get_first_node_in_group("game_ui") if t else null


## J: the journal.
static func open_journal(tab: String = "") -> void:
	StoryJournal.page = -1
	StoryJournal.open(_ui(), tab)


## E at one of the valley's people.
static func talk(who: String) -> void:
	if is_instance_valid(hud_node) and hud_node.talk:
		hud_node.talk.open(who)


## E at something the story left to be found: tell the host, and read it right away.
static func take(id: String) -> void:
	if not StoryDefs.PICKUPS.has(id) or not pickup_waiting(id):
		return
	Game.request("story_take", [id])
	StoryJournal.note_card(_ui(), "story_note", id, "Keep it in the journal   (E)")


static func pickup_waiting(id: String) -> bool:
	if id == "late_letter_1":
		return StoryState.flags.has("mail_in")
	return StoryState.waiting_for("took", id)


## Pause menu: read the last talk that moved the story once more.
static func replay_talk() -> void:
	var who := StoryState.last_talk.get_slice("|", 0)
	var key := StoryState.last_talk.get_slice("|", 1)
	if StoryState.last_talk == "" or not StoryTexts.TALKS.has(key) or not is_instance_valid(hud_node) or hud_node.talk == null:
		Events.toast.emit("Nobody has told you anything yet.")
		return
	hud_node.talk.open_lines(who, StoryTexts.TALKS[key])


## "Show me" on a line of the checklist: this player follows that part from now on.
static func follow(part_id: String) -> void:
	StoryState.focus = part_id
	if is_instance_valid(hud_node):
		if hud_node.nav and is_instance_valid(hud_node.nav) and hud_node.nav.tracking():
			hud_node.nav.stop()
		hud_node.refresh()


## Does the ranch have what a person asks for? (ranch storage; the host checks again)
static func can_give(what: String) -> bool:
	if what == "venison":
		return int(Game.inventory.get("meat_venison", 0)) >= 4
	return false


## Host: four venison cuts for Hattie - from the giver's hands, then cuts lying near her, then the ranch storage.
## Nothing is taken unless all four are there.
static func _take_venison(peer: int, at: Vector3) -> bool:
	const KIND := "meat_venison"
	const N := 4
	var h := ItemsExt.held(peer) if ItemsExt.ON else []
	var in_hands := int(h[1]) if not h.is_empty() and String(h[0]) == KIND else 0
	var near := ItemsExt.count_near(at, KIND, 12.0) if ItemsExt.ON and at != Vector3.INF else 0
	var stored := int(Game.inventory.get(KIND, 0))
	if in_hands + near + stored < N:
		return false
	var left := N
	if in_hands > 0:
		var got := ItemsExt.take_held(peer)
		var use := mini(left, int(got[1]))
		if int(got[1]) > use:
			ItemsExt.give(peer, KIND, int(got[1]) - use)
		left -= use
	if left > 0 and near > 0:
		left -= ItemsExt.consume_near(at, KIND, mini(left, near), 12.0)
	if left > 0:
		Game.inventory[KIND] = stored - left
		left = 0
	Game._mark("econ")
	return true


# ------------------------------------------------------------------ the plug-in board's hooks (scripts/ext/ext.gd)

static func flat_rects() -> Array:
	return []


static func roads() -> Array:
	return []


static func places() -> Array:
	return []


static func height_offset(_x: float, _z: float) -> float:
	return 0.0


static func build(root: Node3D) -> void:
	StoryPeople.forget()
	hud_node = StoryHud.new()
	root.add_child(hud_node)


static func _peer_pos(peer: int) -> Vector2:
	var node := Game._player_node(peer)
	if node == null:
		return Vector2.INF
	var body: Node3D = node
	var seat: Variant = node.get("seat_vehicle")
	if seat is Node3D and is_instance_valid(seat):
		body = seat
	var gp := body.global_position
	var room := StoreInteriors.room_of(gp)
	if room != "":
		gp = StoreInteriors.outside(room)
	return Vector2(gp.x, gp.z)


static func _near(peer: int, at: Vector2, r: float) -> bool:
	if at == Vector2.INF:
		return false
	var pp := _peer_pos(peer)
	if pp != Vector2.INF and pp.distance_to(at) <= r:
		return true
	# where the player really stands (on the new map a street can lie where today's store interiors are kept,
	# and the interior rule above would move the player to an old shop door)
	var node := Game._player_node(peer)
	if node == null:
		return false
	var seat: Variant = node.get("seat_vehicle")
	var body: Node3D = seat if seat is Node3D and is_instance_valid(seat) else node
	return Vector2(body.global_position.x, body.global_position.z).distance_to(at) <= r


## Host only. Request names start with "story_". true = handled.
static func handle(peer: int, action: String, args: Array) -> bool:
	match action:
		"story_read":
			if Game._str_arg(args, 0) == "letter_0":
				StoryState.note("read", "letter_0", 1, peer)
			return true
		"story_reach":
			var spot := Game._str_arg(args, 0)
			if spot == "" or not StoryState.waiting_for("reached", spot):
				return true
			var r := REACH_R
			for row: Dictionary in StoryState.open_links():
				for need: Dictionary in (row.link as Dictionary).needs:
					if String(need.k) == "reached" and String(need.t) == spot:
						r = float((row.link as Dictionary).get("r", REACH_R))
			if _near(peer, StoryDefs.spot(spot), r + REACH_SLACK):
				StoryState.note("reached", spot, 1, peer)
			return true
		"story_talk":
			var who := Game._str_arg(args, 0)
			if not StoryPeople.PEOPLE.has(who):
				return true
			var pp := StoryPeople.pos(who)
			if pp != Vector3.INF and not _near(peer, Vector2(pp.x, pp.z), StoryPeople.HOST_REACH):
				print("[story] host: a talk with %s refused - the friend is at %s, %s at %s" % [who, str(_peer_pos(peer)), who, str(pp)])
				return true
			var said := String(StoryPeople.card(who).key)
			for row: Dictionary in StoryState.open_links():
				var link: Dictionary = row.link
				if String(link.get("talk", "")) != who:
					continue
				for need: Dictionary in link.needs:
					if String(need.k) == "talked" and String(need.t) == who:
						if Net.players.size() > 1:
							Game._announce("%s is talking to %s." % [Net.player_name(peer), StoryPeople.name_of(who)])
						if StoryTexts.TALKS.has(said):
							StoryState.last_talk = "%s|%s" % [who, said]
						StoryState.note("talked", who, 1, peer)
						return true
					if String(need.k) == "gave" and String(need.t) == "venison":
						if _take_venison(peer, pp):
							StoryState.note("gave", "venison", 1, peer)
						else:
							Game._toast_to(peer, "Hattie wants 4 wrapped venison cuts: carry them to her, or put them in the ranch storage.")
						return true
			return true
		"story_table":
			var tid := Game._str_arg(args, 0)
			if StoryTable.TABLES.has(tid) and StoryTable.waiting(tid):
				var sp := StoryDefs.spot(String(StoryTable.TABLES[tid].spot))
				if sp == Vector2.INF or _near(peer, sp, 20.0):
					var words := StoryTable.pack(tid, peer)
					if words != "":
						Game._toast_to(peer, words)
			return true
		"story_dog":   # a wave: Button comes to you; a second wave while he is with you: he shows the way
			if not Net.players.has(peer):
				return true
			if int(StoryState.flags.get("dog", 0)) == peer:
				StoryState.flags["dog_go"] = (int(StoryState.flags.get("dog_go", 0)) + 1) % 100000
			else:
				StoryState.flags["dog"] = peer
			Game.ext_sync("story")
			return true
		"story_take":
			var id := Game._str_arg(args, 0)
			if not StoryDefs.PICKUPS.has(id) or not pickup_waiting(id):
				return true
			if not _near(peer, StoryDefs.pickup_spot(id), 16.0):
				return true
			if id == "late_letter_1":
				StoryState.flags.erase("mail_in")
				StoryState.add_clue(id)
				Game.ext_sync("story")
			else:
				StoryState.note("took", id, 1, peer)
			if Net.players.size() > 1:
				Game._announce("%s found something: %s." % [Net.player_name(peer), String(StoryTexts.note(id).get("title", "a note")).to_lower()])
			return true
	return false


## Saved and sent to late joiners.
static func state() -> Dictionary:
	return StoryState.state()


## Take a state from a save file or from the host. {} means a brand-new game: reset to defaults.
static func apply_state(d: Dictionary) -> void:
	StoryState.apply_state(d)


# ------------------------------------------------------------------ rule checks
## The events of 18.4 that play the whole story, chapter by chapter: [kind, tag, n].
const WALK := [
	[["read", "letter_0", 1], ["reached", "cabin_door", 1], ["took", "coffee_tin", 1], ["took", "toolbox", 1]],
	[["brought", "cabin_roof", 6], ["repair", "cabin_roof", 1], ["repair", "cabin_door", 1], ["stove_lit", "", 1],
		["caught", "chicken", 1], ["caught", "chicken", 1], ["repair", "coop_gap", 1], ["repair", "coop_gap", 1], ["repair", "coop_gap", 1],
		["fed", "coop", 1], ["watered", "coop", 1], ["fuel_added", "", 1], ["reached", "market_ramp", 1], ["bought", "feed", 1],
		["bought", "chicken", 4], ["talked", "juniper", 1], ["housed", "chicken", 4], ["slept", "", 1]],
	[["collected", "egg", 8], ["repair", "mailbox", 1], ["felled", "", 1], ["felled", "", 1], ["felled", "", 1], ["sawn", "", 12], ["sold", "egg", 12]],
	[["repair", "barn_frame", 1], ["repair", "barn_walls", 1], ["repair", "barn_roof", 1], ["took", "tin_box", 1]],
	[["bought", "pig", 1], ["home", "pig", 1], ["housed", "pig", 1], ["talked", "hattie", 1], ["range_hits", "", 3], ["hunted", "deer", 1],
		["skinned", "deer", 1], ["quartered", "deer", 1], ["cut", "meat_venison", 8], ["gave", "venison", 1], ["talked", "hattie", 1]],
	[["opened", "hb_gate", 1], ["opened", "hb_school", 1], ["found", "star_plan", 1], ["found", "flight_chart", 1], ["found", "plane_part", 5],
		["reached", "hb_tower", 1], ["sold", "cheese", 20]],
	[["talked", "juno", 1], ["plane_fixed", "", 1], ["lesson_done", "", 1], ["packed", "winter_table", 1]],
	[["landed", "sf_strip", 1], ["delivered", "winter_table", 1], ["reached", "sf_hall", 1], ["talked", "wendell", 1], ["talked", "grandpa", 1]],
	[["repair", "well_winch", 1], ["delivered", "bell", 1], ["delivered", "clockwork", 1], ["delivered", "lens", 1], ["delivered", "feast", 1],
		["star_raised", "", 1], ["lit", "star", 1]],
]


## Rule checks for the unit tests: a list of failure texts, empty = all passed.
static func selftest() -> Array:
	var bad: Array = []
	bad.append_array(Spots.selftest())
	bad.append_array(StoryDefs.selftest())
	bad.append_array(StoryTexts.selftest())
	bad.append_array(StoryTable.selftest())
	var keep := StoryState.state()
	var keep_wallet := Game.wallet
	var keep_loan := Game.loan
	# 1. a new ranch: the letter, nothing locked open
	StoryState.reset()
	if hud().is_empty() or String(hud().text) != "Read Grandpa's letter":
		bad.append("story: a new ranch must start with 'Read Grandpa's letter'")
	if open("hb_gate") and not Game.sandbox:
		bad.append("story: the Hollowbrook gate must be locked at the start")
	if not open("anything else"):
		bad.append("story: an id the story does not lock must be open")
	# 2. things that count early and things that do not
	note("talked", "juniper")
	note("repair", "mailbox")
	# 3. the whole story by the events of 18.4
	for ci in WALK.size():
		if StoryState.ch != ci:
			bad.append("story: before the events of chapter %d the story is at chapter %d step %d" % [ci, StoryState.ch, StoryState.step])
			break
		for ev: Array in WALK[ci]:
			var h := hud()
			if h.is_empty() or String(h.text) == "" or String(h.why) == "" or (h.checklist as Array).size() > 4:
				bad.append("story: chapter %d step %d has no proper objective line" % [StoryState.ch, StoryState.step])
			if ci == 2 and String(ev[0]) == "repair" and String(ev[1]) == "mailbox":
				if StoryState.ch != 2 or StoryState.step != 2:
					bad.append("story: a mailbox mended early must tick 'Fix the mailbox' by itself (at ch %d step %d)" % [StoryState.ch, StoryState.step])
				continue      # it was mended in chapter 0 (above)
			if ci == 1 and String(ev[0]) == "talked":
				if StoryState.step != 2 or not StoryState.waiting_for("talked", "juniper"):
					bad.append("story: a hello said before the story asked must not count")
			note(String(ev[0]), String(ev[1]), int(ev[2]), 0)
		if ci == 3 and open("hb_gate"):
			bad.append("story: the Hollowbrook gate opened before Hattie's tale")
		if ci == 4 and not open("hb_gate"):
			bad.append("story: the Hollowbrook gate must open with the end of chapter 4")
	if not StoryState.finished():
		bad.append("story: the events of 18.4 do not reach the ending (stuck at chapter %d step %d: %s)" % [StoryState.ch, StoryState.step, StoryState.now_text()])
	if not open("star_lit"):
		bad.append("story: the Star is not lit at the end")
	if StoryState.clues.size() < 8:
		bad.append("story: only %d clues in Notes at the end" % StoryState.clues.size())
	if Game.wallet != keep_wallet + Defs.FULL_DINNER_REWARD + Defs.FULL_FESTIVAL_PURSE:
		bad.append("story: the dinner reward and the festival purse were not paid exactly once")
	# after the ending: Grandpa's wish of the day shows, counts, pays once and ends
	var before_wish := Game.wallet
	StoryState.flags["wish"] = 1
	StoryState.flags["wish_n"] = 0
	if String(hud().get("chapter", "")) != "GRANDPA'S WISH" or not String(hud().get("text", "")).ends_with("(0/12)"):
		bad.append("story: after the ending Grandpa's wish must be the objective line (now: %s)" % String(hud().get("text", "")))
	note("collected", "egg", 12)
	note("collected", "egg", 12)
	if Game.wallet != before_wish + StoryDefs.WISH_PAY or not StoryState.wish().is_empty():
		bad.append("story: Grandpa's wish must pay once and then end")
	Game.wallet = before_wish
	var size := var_to_bytes(StoryState.state()).size()
	if size > 3000:
		bad.append("story: the state is %d bytes at the end (keep it under 3000)" % size)
	# 4. save and load give the same story; junk is refused
	var snap := StoryState.state()
	StoryState.apply_state(JSON.parse_string(JSON.stringify(snap)))
	if JSON.stringify(StoryState.state()) != JSON.stringify(snap):
		bad.append("story: the state does not survive save and load")
	StoryState.apply_state({"ch": "x", "step": -5, "pos": 7, "counts": {"a": []}, "tot": {"zzz": 9}, "clues": [1, "nope"], "flags": {"x": "y"}, "sold_total": -3})
	if StoryState.ch != 0 or StoryState.step != 0 or not StoryState.tot.is_empty() or not StoryState.clues.is_empty() or StoryState.sold_total != 0:
		bad.append("story: a broken state was not cleaned")
	# 5. the owner's "skip step" alone reaches the ending
	StoryState.reset()
	var presses := 0
	while not StoryState.finished() and presses < 200:
		StoryState.skip_step()
		presses += 1
	var steps_total := 0
	for ci in StoryDefs.count():
		steps_total += StoryDefs.steps(ci).size()
	if not StoryState.finished() or presses != steps_total:
		bad.append("story: 'skip step' needed %d presses for %d steps" % [presses, steps_total])
	if StoryState.go_to(4) == "" or StoryState.ch != 4 or StoryState.step != 0 or not StoryState.clues.has("tin_box"):
		bad.append("story: 'go to chapter 4' did not land at its start with the earlier clues")
	# put everything back as it was
	StoryState.apply_state(keep)
	Game.wallet = keep_wallet
	Game.loan = keep_loan
	return bad


## `--shot ext_story...`: the picture tour and the two-PC check (scripts/ext/story/story_shots.gd).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await StoryShots.run(mode, main, player)
