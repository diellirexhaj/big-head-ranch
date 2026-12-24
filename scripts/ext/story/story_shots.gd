class_name StoryShots
extends RefCounted
## `--shot ext_story`        : the picture tour. Plays chapters 0 to 2 the way the other packages will drive them
##                             (by sending the events of 18.4), with real key presses where a player presses keys
##                             (E on the letter, E to talk, J for the journal, H for "What now?", mouse on the tabs).
##                             Pictures: shots/full/story_1600_<nn>_<name>.png and story_1280_<nn>_<name>.png
## `--shot ext_story_late`   : the picture tour of chapters 3 to 8 and the ending (owner's "go to chapter 3",
##                             then the events of 18.4, E at the tin box and E in every talk): story_<w>_late_*.png
## `--shot ext_story_host`   : two-PC check, the host: starts the story, waits for a friend, goes on by events.
## `--shot ext_story_friend` : two-PC check, the late joiner: "the story so far", the same objective line, a
##                             "walk up to" step and a talk done over the network, made-up requests refused.
## Every check prints "[storycheck] PASS ..." or "[storycheck] FAIL ..."; the last line is "[story] ... DONE fails=N".
const StoryPhotos := preload("res://scripts/ext/story/story_photos.gd")

const OUT := "res://shots/full/"

static var _fails := 0
static var _n := 0
static var _prefix := ""


static func _frames(main: Node, n: int) -> void:
	for i in n:
		await main.get_tree().process_frame


static func _wait(main: Node, secs: float) -> void:
	await main.get_tree().create_timer(secs).timeout


static func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
	print("[storycheck] %s %s" % ["PASS" if ok else "FAIL", what])


## Every picture is saved twice: at 1600 x 900 and at 1280 x 720 (the window is resized in between), so one
## run of the game gives both sets.
static func _pic(main: Node, name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_n += 1
	DirAccess.make_dir_recursive_absolute(OUT)
	for size: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		if DisplayServer.window_get_size() != size:
			DisplayServer.window_set_size(size)
			await _frames(main, 5)
		await RenderingServer.frame_post_draw
		var path := "%sstory_%d_%s%02d_%s.png" % [OUT, size.x, _prefix, _n, name]
		main.get_viewport().get_texture().get_image().save_png(path)
		print("[shot] saved ", path)


static func _key(main: Node, keycode: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = keycode
		ev.keycode = keycode
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(main, 3)


static func _click(main: Node, c: Control) -> void:
	if c == null:
		_check(false, "the button to click exists")
		return
	await _frames(main, 2)
	var at := c.get_global_rect().get_center()
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	main.get_viewport().push_input(mv, true)
	await _frames(main, 1)
	for down: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		main.get_viewport().push_input(ev, true)
		await _frames(main, 2)


static func _button(root: Node, text: String) -> Button:
	if root == null:
		return null
	for b: Node in root.find_children("*", "Button", true, false):
		if (b as Button).text == text and (b as Button).is_visible_in_tree():
			return b as Button
	return null


static func _put(player: Node3D, id: String, off: Vector2 = Vector2.ZERO, look_at_id: String = "") -> void:
	var at := StoryDefs.spot(id) + off
	NavExt._put(player, at, 0.0)
	if look_at_id != "":
		NavExt._look(player, StoryDefs.spot(look_at_id))


## Stand 1.8 m in front of a person, on the side toward the ranch gate (in the yard, people stand in rows across
## that line, so the camera behind the player looks along the row's gap, not into a neighbour).
static func _face(player: Node3D, at: Vector3) -> void:
	var p := Vector2(at.x, at.z)
	var g := StoryDefs.spot("gate")
	var dir := Vector2(0.0, 1.0) if g == Vector2.INF or g.distance_to(p) < 1.0 else (g - p).normalized()
	NavExt._put(player, p + dir * 1.8, 0.0)
	NavExt._look(player, p)


## A set camera beside a player and the dog: from the side of the line between them, a little above, looking
## at the dog (the build seat's picture camera; _own_view gives the player's camera back).
static func _frame_pair(main: Node, player: Node3D, dog: Node3D, dist: float) -> void:
	var a := player.global_position
	var b := dog.global_position
	var mid := (a + b) * 0.5
	var along := b - a
	along.y = 0.0
	var side := Vector3(-along.z, 0.0, along.x).normalized() if along.length() > 0.1 else Vector3(1, 0, 0)
	BuildShots._cam(main, mid + side * dist + Vector3(0, 1.3, 0), b + Vector3(0, 0.35, 0), 50.0)


static func _ev(kind: String, tag: String = "", n: int = 1, peer: int = 0) -> void:
	StoryExt.note(kind, tag, n, peer)


static func _line() -> String:
	return String(StoryExt.hud().get("text", ""))


static func _at(ch: int, step: int) -> bool:
	return StoryState.ch == ch and StoryState.step == step


static func run(mode: String, main: Node, player: Node3D) -> void:
	var tree: SceneTree = main.get_tree()
	await tree.process_frame
	_fails = 0
	_n = 0
	if mode == "story_host":
		await _host(main, player)
	elif mode == "story_friend":
		await _friend(main, player)
	elif mode == "story_late":
		await _tour_late(main, player)
	elif mode == "story_map":
		await _tour_map(main, player)
	elif mode == "story_diag":
		await _diag_stall(main, player)
	elif mode == "story_guide":
		await _guide_walk(main, player)
	else:
		await _tour(main, player)
	tree.quit()


# ---------------------------------------------------------------- the picture tour
static func _tour(main: Node, player: Node3D) -> void:
	var hud := StoryExt.hud_node
	main.ui.visible = true
	Game.minutes = 8.5 * 60.0
	_put(player, "gate", Vector2.ZERO, "cabin_door")
	# --- chapter 0: the letter opens by itself
	for i in 40:
		if String(main.ui.open_panel) == "story_letter":
			break
		await _wait(main, 0.25)
	_check(String(main.ui.open_panel) == "story_letter", "Grandpa's letter opens by itself on a new ranch")
	await _wait(main, 0.8)
	await _pic(main, "letter")
	await _key(main, KEY_E)
	await _wait(main, 1.6)
	_check(_at(0, 1) and _line() == "Walk up to the cabin", "E folds the letter away and the first objective is 'Walk up to the cabin' (now: %s)" % _line())
	_check(hud.nav.tracking() and hud.nav.dest_id == "story", "the arrow and the route lead to the cabin")
	await _pic(main, "walk_to_cabin")
	# --- walking there completes the step (the host checks the place)
	_put(player, "cabin_door", Vector2(5.0, 2.5), "cabin_door")
	await _wait(main, 1.6)
	_check(_at(0, 2), "standing at the cabin door completes 'Walk up to the cabin'")
	await _pic(main, "coffee_tin")
	_ev("took", "coffee_tin", 1, Net.my_id())
	await _wait(main, 0.6)
	_ev("took", "toolbox", 1, Net.my_id())
	await _wait(main, 1.4)
	_check(_at(1, 0) and (StoryExt.hud().checklist as Array).size() == 4, "chapter 1 opens with one line and a checklist of four")
	await _pic(main, "chapter1_checklist")
	# --- Button, Grandpa's old dog: a wave (G) calls him over from the porch (on the open snow by the gate)
	_put(player, "gate", Vector2(-10.0, 3.0), "cabin_door")
	await _wait(main, 0.8)
	await _key(main, KEY_G)
	await _wait(main, 5.0)
	_check(int(StoryState.flags.get("dog", 0)) == Net.my_id(), "a wave (G) calls Button")
	var dog := main.get_tree().root.find_child("StoryButton", true, false) as Node3D
	_check(dog != null and dog.global_position.distance_to(player.global_position) < 4.0, "Button came to the player")
	if dog != null:   # a set camera beside the two of them, low, so the dog fills the picture
		_frame_pair(main, player, dog, 3.6)
		await _wait(main, 0.4)
	await _pic(main, "button_comes")
	BuildShots._own_view(player as Player)
	# a second wave: he trots a few steps toward the open step's goal, waits, and comes back
	var goal: Vector3 = StoryExt.hud().get("target", Vector3.ZERO)
	var before_d := dog.global_position.distance_to(goal) if dog != null else 0.0
	NavExt._look(player, Vector2(goal.x, goal.z))
	await _key(main, KEY_G)
	await _wait(main, 2.5)
	_check(dog != null and goal != Vector3.ZERO and dog.global_position.distance_to(goal) < before_d - 1.0, "a second wave: Button trots toward the goal")
	if dog != null:   # from behind and above the player: the dog ahead, the gold arrow and the goal beyond
		var back := (player.global_position - dog.global_position)
		back.y = 0.0
		back = back.normalized() if back.length() > 0.1 else Vector3(0, 0, 1)
		BuildShots._cam(main, player.global_position + back * 4.5 + Vector3(0, 2.6, 0), dog.global_position + Vector3(0, 0.4, 0), 50.0)
		await _wait(main, 0.3)
	await _pic(main, "button_shows_way")
	BuildShots._own_view(player as Player)
	await _wait(main, 1.0)
	# --- the journal, with the real J key and the mouse on the tabs
	await _key(main, KEY_J)
	await _wait(main, 0.6)
	if String(main.ui.open_panel) != StoryJournal.PANEL:
		_check(false, "J opens the journal")
		StoryExt.open_journal()
		await _wait(main, 0.6)
	else:
		_check(true, "J opens the journal")
	await _pic(main, "journal_story")
	for t: String in ["Notes", "How-to", "Chores", "Orders", "Prices"]:
		await _click(main, _button(main.ui.panel_root, t))
		await _wait(main, 0.45)
		_check(StoryJournal.tab == t, "the mouse opens the %s tab" % t)
		await _pic(main, "journal_" + t.to_lower().replace("-", ""))
	await _click(main, _button(main.ui.panel_root, "Story"))
	await _wait(main, 0.3)
	await _key(main, KEY_J)
	await _wait(main, 0.5)
	_check(String(main.ui.open_panel) == "", "J closes the journal again")
	# --- chapter 1, the checklist: counts and ticks
	_put(player, "barn_site", Vector2(15.0, 9.0), "cabin_door")
	_ev("brought", "cabin_roof", 2, Net.my_id())
	await _wait(main, 1.0)
	StoryExt.follow("roof")
	await _wait(main, 0.6)
	_check(_line().ends_with("(2/6)"), "two planks brought: the line counts (2/6) (now: %s)" % _line())
	await _pic(main, "roof_2_of_6")
	_ev("brought", "cabin_roof", 4, Net.my_id())
	_ev("repair", "cabin_roof", 1, Net.my_id())
	_ev("repair", "cabin_door")
	_ev("stove_lit")
	_ev("caught", "chicken")
	await _wait(main, 1.2)
	await _pic(main, "checklist_ticks")
	_ev("caught", "chicken")
	for i in 3:
		_ev("repair", "coop_gap")
	_ev("fed", "coop")
	_ev("watered", "coop")
	await _wait(main, 0.8)
	_check(_at(1, 0) and _line().begins_with("Pour the fuel"), "the last open line of the list becomes the objective (now: %s)" % _line())
	_ev("fuel_added")
	await _wait(main, 1.4)
	_check(_at(1, 1), "all five lines done: 'Drive to Bramble's livestock market'")
	_put(player, "gate", Vector2(3.0, 0.0), "cabin_door")
	await _wait(main, 1.6)
	await _pic(main, "drive_to_town")
	# --- Old Town: arriving completes the step; the diner talk with the real E key
	_put(player, "market_ramp", Vector2(2.0, 3.0), "market_ramp")
	await _wait(main, 2.0)
	_check(_at(1, 2), "arriving at the livestock market completes the drive")
	await _pic(main, "town_checklist")
	var jp := StoryPeople.pos("juniper")
	_check(jp != Vector3.INF, "Chef Juniper stands in Old Town")
	if jp != Vector3.INF:
		_face(player, jp)
		StoryExt.follow("juniper")
		await _wait(main, 1.0)
		await _pic(main, "at_juniper")
		await _key(main, KEY_E)
		await _wait(main, 0.6)
		_check(hud.talk.is_open(), "E starts the talk with Chef Juniper")
		await _pic(main, "talk_juniper_1")
		await _key(main, KEY_E)
		await _wait(main, 0.4)
		await _key(main, KEY_E)
		await _wait(main, 0.4)
		await _pic(main, "talk_juniper_3")
		await _key(main, KEY_E)
		await _wait(main, 1.0)
		_check(not hud.talk.is_open() and not StoryState.waiting_for("talked", "juniper"), "after the last line the hello is ticked off")
		_check(StoryState.clues.has("juniper_order"), "Juniper's order is in Notes")
	_ev("bought", "feed", 1, Net.my_id())
	_ev("bought", "chicken", 4, Net.my_id())
	await _wait(main, 1.2)
	_check(_at(1, 3), "town list done: 'Bring the hens home'")
	# --- home at dusk, to bed
	Game.minutes = 20.6 * 60.0
	_put(player, "coop_site", Vector2(4.0, 3.0), "cabin_door")
	_ev("housed", "chicken", 4, Net.my_id())
	await _wait(main, 2.0)
	_check(_at(1, 4) and _line() == "Go to bed in the cabin", "hens out: 'Go to bed in the cabin'")
	await _pic(main, "go_to_bed_dusk")
	_ev("slept")
	Game.minutes = 6.5 * 60.0
	await _wait(main, 1.5)
	_check(_at(2, 0), "a night's sleep ends chapter 1 and opens chapter 2")
	await _pic(main, "chapter2_begins")
	await _wait(main, 3.5)
	# --- "What now?" with the real H key
	await _key(main, KEY_H)
	await _wait(main, 0.6)
	_check(hud._card_kind == "now", "H shows the What now? card")
	await _pic(main, "what_now")
	await _wait(main, 5.5)
	_check(hud._card_kind == "", "the card goes away by itself after five seconds")
	# --- chapter 2
	_ev("collected", "egg", 8, Net.my_id())
	await _wait(main, 0.5)
	_ev("repair", "mailbox", 1, Net.my_id())
	await _wait(main, 0.8)
	_check(_at(2, 2) and StoryState.flags.has("mail_due"), "mailbox mended: the post is due at noon")
	_put(player, "woodlot", Vector2(0.0, 4.0), "saw_bench")
	_ev("felled", "", 2, Net.my_id())
	_ev("sawn", "", 8, Net.my_id())
	await _wait(main, 1.2)
	await _pic(main, "fell_and_saw")
	_ev("felled")
	_ev("sawn", "", 4)
	Game.minutes = 12.05 * 60.0
	await _wait(main, 2.2)
	_check(StoryState.flags.has("mail_in"), "at noon Pip's van leaves the late letter")
	_put(player, "mailbox", Vector2(1.2, 1.2), "mailbox")
	await _wait(main, 1.2)
	await _pic(main, "letter_in_mailbox")
	await _key(main, KEY_E)
	await _wait(main, 0.9)
	_check(String(main.ui.open_panel) == "story_note", "E at the mailbox opens the late letter")
	await _pic(main, "late_letter")
	await _key(main, KEY_E)
	await _wait(main, 0.8)
	_check(StoryState.clues.has("late_letter_1") and not StoryState.flags.has("mail_in"), "the late letter is kept in Notes")
	_check(_at(2, 3), "trees and planks done: 'Take 12 eggs to the diner's back door'")
	await _pic(main, "egg_order")
	_ev("sold", "egg", 12, Net.my_id())
	await _wait(main, 1.5)
	_check(_at(3, 0) and StoryExt.open("order_board"), "the first order ends chapter 2; the order board is open")
	await _pic(main, "chapter3_begins")
	await _wait(main, 3.0)
	# --- leafing back in the journal, the prices page, the late-join card
	StoryExt.open_journal()
	await _wait(main, 0.6)
	await _click(main, _button(main.ui.panel_root, "<  Earlier"))
	await _wait(main, 0.5)
	await _pic(main, "journal_earlier_page")
	await _click(main, _button(main.ui.panel_root, "Prices"))
	await _wait(main, 0.5)
	await _pic(main, "journal_prices_eggs")
	main.ui._close_panel()
	await _wait(main, 0.4)
	hud.show_so_far()
	await _wait(main, 0.8)
	await _pic(main, "story_so_far_card")
	# --- the owner's skip: F10, the World tab, the mouse on "Skip step" (needs --admin-test)
	var before := StoryState.step
	var adm := main.get_tree().root.find_child("AdminPanel", true, false)
	if adm and adm.has_method("open"):
		adm.call("open")
		await _wait(main, 0.4)
		adm.call("show_tab", "World")
		await _wait(main, 0.6)
		await _pic(main, "admin_skip_step")
		var sk := adm.find_child("StorySkip", true, false) as Button
		await _click(main, sk)
		await _wait(main, 0.8)
		await _pic(main, "admin_skipped")
		adm.call("close")
	else:
		print("[story] no admin panel (start with --admin-test): skipping by code")
		StoryState.skip_step()
	await _wait(main, 0.6)
	_check(_at(3, before + 1), "the owner's 'Skip step' moves one step on")
	print("[story] TOUR DONE fails=%d pictures=%d" % [_fails, _n])


# ---------------------------------------------------------------- two PCs: the host
static func _host(main: Node, _player: Node3D) -> void:
	main.ui.visible = true
	Game.minutes = 9.0 * 60.0
	_ev("read", "letter_0", 1, 1)
	_ev("reached", "cabin_door", 1, 1)
	_ev("took", "coffee_tin", 1, 1)
	_ev("took", "toolbox", 1, 1)
	_ev("brought", "cabin_roof", 6, 1)
	_ev("repair", "cabin_roof", 1, 1)
	_check(_at(1, 0), "host: the story is in chapter 1 before the friend arrives")
	var t := 0.0
	while Net.players.size() < 2 and t < 900.0:      # the friend's world takes minutes to build on a busy PC
		await _wait(main, 0.5)
		t += 0.5
	_check(Net.players.size() >= 2, "host: a friend joined")
	await _wait(main, 9.0)                   # the friend reads "the story so far"
	for ev: Array in [["repair", "cabin_door", 1], ["stove_lit", "", 1], ["caught", "chicken", 2], ["repair", "coop_gap", 3], ["fed", "coop", 1], ["watered", "coop", 1], ["fuel_added", "", 1]]:
		_ev(String(ev[0]), String(ev[1]), int(ev[2]), 1)
		await _wait(main, 0.3)
	_check(_at(1, 1), "host: the checklist is done, 'Drive to the livestock market'")
	t = 0.0
	while not _at(1, 2) and t < 40.0:         # the FRIEND arrives in town
		await _wait(main, 0.5)
		t += 0.5
	_check(_at(1, 2), "host: the friend's arrival in town moved the step (checked on the host)")
	t = 0.0
	while StoryState.waiting_for("talked", "juniper") and t < 40.0:   # the FRIEND talks to Juniper
		await _wait(main, 0.5)
		t += 0.5
	_check(not StoryState.waiting_for("talked", "juniper"), "host: the friend's hello at the diner counted")
	await _wait(main, 3.0)                   # the friend sends made-up requests now
	_check(_at(1, 2), "host: made-up requests from the friend changed nothing")
	_ev("bought", "feed", 1, 1)
	_ev("bought", "chicken", 4, 1)
	_ev("housed", "chicken", 4, 1)
	_ev("slept")
	await _wait(main, 6.0)
	_check(_at(2, 0), "host: chapter 2")
	print("[story] HOST DONE fails=%d at ch%d step%d" % [_fails, StoryState.ch, StoryState.step])
	await _wait(main, 25.0)                  # the friend still calls Button


# ---------------------------------------------------------------- two PCs: the friend who joins late
static func _friend(main: Node, player: Node3D) -> void:
	var hud := StoryExt.hud_node
	main.ui.visible = true
	var t := 0.0
	while StoryState.ch < 1 and t < 40.0:
		await _wait(main, 0.25)
		t += 0.25
	_check(_at(1, 0), "friend: the host's story arrived (chapter 1, the checklist)")
	t = 0.0
	while hud._card_kind != "sofar" and t < 6.0:
		await _wait(main, 0.25)
		t += 0.25
	_check(hud._card_kind == "sofar", "friend: 'The story so far' card shows for a late joiner")
	_check(String(main.ui.open_panel) == "", "friend: no letter for a late joiner")
	_put(player, "gate", Vector2(2.0, 2.0), "cabin_door")
	await _wait(main, 1.0)
	await _pic(main, "friend_story_so_far")
	_check(_line() != "" and (StoryExt.hud().checklist as Array).size() >= 3, "friend: the same objective line and checklist (now: %s)" % _line())
	_check(hud.nav.tracking() and hud.nav.dest_id == "story", "friend: the arrow points at the open step")
	t = 0.0
	while not _at(1, 1) and t < 40.0:
		await _wait(main, 0.25)
		t += 0.25
	_check(_at(1, 1), "friend: sees the host finish the checklist")
	await _wait(main, 0.8)
	await _pic(main, "friend_drive_to_town")
	_put(player, "market_ramp", Vector2(2.0, 3.0), "market_ramp")
	t = 0.0
	while not _at(1, 2) and t < 12.0:
		await _wait(main, 0.25)
		t += 0.25
	_check(_at(1, 2), "friend: arriving in town completes the step for everyone")
	var jp := StoryPeople.pos("juniper")
	_face(player, jp)
	StoryExt.follow("juniper")
	await _wait(main, 1.2)
	await _key(main, KEY_E)
	await _wait(main, 0.6)
	_check(hud.talk.is_open(), "friend: E starts the talk with Chef Juniper")
	await _pic(main, "friend_talk")
	for i in 3:
		await _key(main, KEY_E)
		await _wait(main, 0.4)
	t = 0.0
	while StoryState.waiting_for("talked", "juniper") and t < 8.0:
		await _wait(main, 0.25)
		t += 0.25
	_check(not StoryState.waiting_for("talked", "juniper"), "friend: the hello is ticked off for everyone")
	Game.request("story_reach", ["hb_tower"])
	Game.request("story_take", ["tin_box"])
	Game.request("story_talk", ["nobody"])
	Game.request("story_read", ["letter_9"])
	Game.request("story_skip", [])
	StoryExt.note("slept")                    # a friend's own note() must do nothing
	await _wait(main, 1.5)
	_check(_at(1, 2), "friend: made-up requests and a friend's own note() change nothing")
	await _pic(main, "friend_town_list")
	t = 0.0
	while StoryState.ch < 2 and t < 30.0:
		await _wait(main, 0.25)
		t += 0.25
	_check(_at(2, 0), "friend: chapter 2 arrives")
	await _wait(main, 1.0)
	await _pic(main, "friend_chapter2")
	# Button: the friend waves, the host decides, the dog comes to the friend on every PC
	_put(player, "cabin_door", Vector2(12.0, 5.0), "cabin_door")
	await _wait(main, 1.0)
	await _key(main, KEY_G)
	t = 0.0
	while int(StoryState.flags.get("dog", 0)) != Net.my_id() and t < 6.0:
		await _wait(main, 0.25)
		t += 0.25
	_check(int(StoryState.flags.get("dog", 0)) == Net.my_id(), "friend: a wave calls Button to the friend (the host decides)")
	await _wait(main, 4.0)
	await _pic(main, "friend_button")
	print("[story] FRIEND DONE fails=%d at ch%d step%d" % [_fails, StoryState.ch, StoryState.step])


# ---------------------------------------------------------------- the picture tour of chapters 3 to 8
## Stand by a person, E through the whole talk; a picture of the first page. True when the talk opened.
static func _talk_through(main: Node, player: Node3D, who: String, pic: String) -> bool:
	var hud := StoryExt.hud_node
	var at := StoryPeople.pos(who)
	_check(at != Vector3.INF, "%s stands somewhere" % StoryPeople.name_of(who))
	if at == Vector3.INF:
		return false
	_face(player, at)
	await _wait(main, 1.2)
	await _key(main, KEY_E)
	await _wait(main, 0.6)
	var opened: bool = hud.talk.is_open()
	_check(opened, "E starts the talk with %s" % StoryPeople.name_of(who))
	if pic != "":
		await _pic(main, pic)
	for i in 8:
		if not hud.talk.is_open():
			break
		await _key(main, KEY_E)
		await _wait(main, 0.35)
	await _wait(main, 0.8)
	return opened


## E at a thing the story left to be found, then E again keeps it in the journal.
static func _take(main: Node, player: Node3D, id: String, pic: String) -> void:
	var at := StoryDefs.pickup_spot(id)
	NavExt._put(player, at + Vector2(2.0, 1.2), 0.0)
	NavExt._look(player, at)
	await _wait(main, 1.2)
	await _key(main, KEY_E)
	await _wait(main, 0.9)
	_check(String(main.ui.open_panel) == "story_note", "E opens what was found (%s)" % id)
	await _pic(main, pic)
	await _key(main, KEY_E)
	await _wait(main, 1.2)


static func _send(main: Node, evs: Array) -> void:
	for ev: Array in evs:
		_ev(String(ev[0]), String(ev[1]), int(ev[2]), Net.my_id())
		await _wait(main, 0.25)


static func _tour_late(main: Node, player: Node3D) -> void:
	_prefix = "late_"
	main.ui.visible = true
	Game.minutes = 9.5 * 60.0
	for i in 40:
		if String(main.ui.open_panel) == "story_letter":
			break
		await _wait(main, 0.25)
	main.ui._close_panel()
	await _wait(main, 0.4)
	StoryState.go_to(3)
	await _wait(main, 1.5)
	_check(_at(3, 0), "the owner's 'go to chapter 3' lands at the barn (now ch%d step%d)" % [StoryState.ch, StoryState.step])
	# --- chapter 3: the barn, then E under stall three
	_put(player, "barn_site", Vector2(16.0, 9.0), "barn_site")
	await _wait(main, 1.4)
	await _pic(main, "ch3_barn")
	await _send(main, [["repair", "barn_frame", 1], ["repair", "barn_walls", 1], ["repair", "barn_roof", 1]])
	await _wait(main, 1.0)
	_check(_at(3, 3) and StoryExt.pickup_waiting("tin_box"), "the barn stands: the tin box waits under stall three")
	await _take(main, player, "tin_box", "ch3_tin_box")
	_check(_at(4, 0), "the tin box ends chapter 3")
	# --- chapter 4: two things side by side, each a little chain
	_put(player, "gate", Vector2(-6.0, 3.0), "barn_site")
	await _wait(main, 1.5)
	_check((StoryExt.hud().checklist as Array).size() == 1, "chapter 4: one line to do and the other thing in the checklist (animal, Hattie)")
	await _pic(main, "ch4_two_things")
	await _talk_through(main, player, "hattie", "ch4_talk_hattie")
	_check(not StoryState.waiting_for("talked", "hattie") or StoryState.waiting_for("range_hits", ""), "the hello to Hattie counted")
	await _send(main, [["bought", "pig", 1], ["home", "pig", 1], ["housed", "pig", 1], ["range_hits", "", 3], ["hunted", "deer", 1],
		["skinned", "deer", 1], ["quartered", "deer", 1], ["cut", "meat_venison", 8], ["gave", "venison", 1]])
	await _wait(main, 1.0)
	_check(_at(4, 1), "venison given: 'Hear Hattie out' (now ch%d step%d)" % [StoryState.ch, StoryState.step])
	await _talk_through(main, player, "hattie", "ch4_hattie_tale")
	_check(_at(5, 0) and StoryExt.open("hb_gate"), "Hattie's tale ends chapter 4 and opens the Hollowbrook gate")
	# --- chapter 5: Hollowbrook (in --yard: the stand-in row outside the gate)
	_put(player, "gate", Vector2(-4.0, -3.0), "hb_gate")
	await _wait(main, 1.5)
	await _pic(main, "ch5_to_hollowbrook")
	await _send(main, [["opened", "hb_gate", 1], ["opened", "hb_school", 1], ["found", "star_plan", 1], ["found", "flight_chart", 1], ["found", "plane_part", 3]])
	await _wait(main, 1.0)
	await _pic(main, "ch5_plane_parts")
	await _send(main, [["found", "plane_part", 2], ["reached", "hb_tower", 1], ["sold", "cheese", 20]])
	await _wait(main, 1.5)
	_check(_at(6, 0), "Hollowbrook done: chapter 6")
	# --- chapter 6: Juno and the Barn Swallow
	await _talk_through(main, player, "juno", "ch6_talk_juno")
	await _send(main, [["plane_fixed", "", 1], ["lesson_done", "", 1]])
	await _wait(main, 1.0)
	await _pic(main, "ch6_winter_table")
	await _send(main, [["packed", "winter_table", 1]])
	await _wait(main, 1.5)
	_check(_at(7, 0), "the crate is packed: chapter 7")
	# --- chapter 7: Starfall House
	await _send(main, [["landed", "sf_strip", 1], ["delivered", "winter_table", 1], ["reached", "sf_hall", 1]])
	await _talk_through(main, player, "wendell", "ch7_talk_wendell")
	await _talk_through(main, player, "grandpa", "ch7_talk_grandpa")
	_check(_at(8, 0), "Grandpa found: chapter 8 (now ch%d step%d)" % [StoryState.ch, StoryState.step])
	_put(player, "well", Vector2(5.0, 3.0), "well")
	await _wait(main, 1.5)
	await _pic(main, "ch8_three_parts")
	# --- chapter 8: the Winter Star
	await _send(main, [["repair", "well_winch", 1], ["delivered", "bell", 1], ["delivered", "clockwork", 1], ["delivered", "lens", 1], ["delivered", "feast", 1], ["star_raised", "", 1]])
	await _wait(main, 1.0)
	Game.minutes = 19.9 * 60.0
	_put(player, "gate", Vector2(-6.0, 2.0), "hb_square")
	await _wait(main, 1.0)
	await _pic(main, "ch8_wait_for_eight")
	Game.minutes = 20.05 * 60.0
	var t := 0.0
	while not StoryState.finished() and t < 8.0:
		await _wait(main, 0.25)
		t += 0.25
	_check(StoryState.finished() and StoryExt.open("star_lit"), "at eight o'clock the Star is lit: the story is finished")
	_put(player, "cabin_door", Vector2(11.0, 1.0), "porch_chair")
	await _wait(main, 1.0)
	var gp := StoryPeople.pos("grandpa")
	var pc := StoryDefs.spot("porch_chair")
	_check(gp != Vector3.INF and Vector2(gp.x, gp.z).distance_to(pc) < 4.0, "Grandpa is back on his porch")
	await _pic(main, "the_end")
	t = 0.0
	while String(main.ui.open_panel) != "story_note" and t < 8.0:
		await _wait(main, 0.25)
		t += 0.25
	_check(String(main.ui.open_panel) == "story_note" and StoryState.clues.has("porch_letter"), "Grandpa's porch letter opens after the Star is lit")
	await _wait(main, 0.5)
	await _pic(main, "porch_letter")
	await _key(main, KEY_E)
	await _wait(main, 1.0)
	Game.minutes = 7.0 * 60.0
	Game.day += 1
	t = 0.0
	while StoryState.wish().is_empty() and t < 5.0:
		await _wait(main, 0.25)
		t += 0.25
	_check(not StoryState.wish().is_empty(), "the next morning Grandpa has a wish")
	_put(player, "cabin_door", Vector2(11.0, 1.0), "porch_chair")
	_check(_line() != "", "after the ending the objective line still says what to do (now: %s)" % _line())
	await _wait(main, 3.0)
	await _pic(main, "after_the_star")
	StoryExt.open_journal("Notes")
	await _wait(main, 0.6)
	await _pic(main, "journal_all_notes")
	StoryExt.open_journal("Story")
	await _wait(main, 0.6)
	await _pic(main, "journal_after")
	await _click(main, _button(main.ui.panel_root, "<  Earlier"))
	await _wait(main, 0.5)
	_check(DisplayServer.get_name() == "headless" or StoryPhotos.get_tex(8) != null, "the last chapter's photo is pinned in the journal")
	await _pic(main, "journal_photo_page")
	main.ui._close_panel()
	print("[story] LATE TOUR DONE fails=%d pictures=%d" % [_fails, _n])


# ---------------------------------------------------------------- the story on the new map (`--newmap`)
## `--shot ext_story_map`: chapters 0 to 4, every part of every step: the objective line, the gold arrow and
## the real place it leads to on the new map (a set camera from the street side), then the owner's skip.
## Prints one "[storymap]" line per target: which spot, where it came from (the plan's spot, a re-housed
## shop's door, a plan door whose building is not re-housed yet, or the stand-in row).
static func _map_where(at_id: String) -> String:
	if at_id == "":
		return "no place (a thing to do anywhere)"
	if Spots.has(at_id):
		return "plan spot"
	if at_id.ends_with("_door"):
		var shop := at_id.trim_suffix("_door")
		if not MapPlan.place(shop).is_empty():
			return "door of '%s' (%s)" % [shop, "re-housed" if MapPlan.rehoused(shop) else "plan lot, building not re-housed yet"]
	return "STAND-IN row"


static func _tour_map(main: Node, player: Node3D) -> void:
	_prefix = "map_"
	main.ui.visible = true
	_check(MapPlan.on(), "the new map is on (start with -- --newmap)")
	await _wait(main, 1.0)
	if String(main.ui.open_panel) != "":
		main.ui._close_panel()
	Game.minutes = 10.0 * 60.0
	var guard := 0
	while StoryState.ch <= 4 and guard < 60:
		guard += 1
		var rows := StoryState.open_links()
		for row: Dictionary in rows:
			var part: Dictionary = row.part
			var link: Dictionary = row.link
			StoryExt.follow(String(part.id))
			await _wait(main, 0.3)
			var h := StoryExt.hud()
			var tg: Vector3 = h.get("target", Vector3.ZERO)
			var at_id := String(link.get("at", ""))
			var who := String(link.get("talk", ""))
			var tag := "c%d_s%d_%s" % [StoryState.ch, StoryState.step, String(part.id)]
			print("[storymap] %s  '%s'  at=%s  %s%s" % [tag, String(h.get("text", "")), at_id, _map_where(at_id), ("  talk: %s at %s" % [who, str(StoryPeople.pos(who))]) if who != "" else ""])
			if at_id != "":
				_check(tg != Vector3.ZERO, "%s: the arrow has a place to lead to (%s)" % [tag, at_id])
			if who != "":
				_check(StoryPeople.pos(who) != Vector3.INF, "%s: %s stands somewhere" % [tag, StoryPeople.name_of(who)])
			if tg == Vector3.ZERO:
				continue
			# the street side: away from the place's building for a shop door, else toward the ranch gate
			var away := Vector3(1, 0, 0)
			var gate := Spots.at("gate")
			if at_id.ends_with("_door") and not MapPlan.place(at_id.trim_suffix("_door")).is_empty():
				away = tg - MapPlan.anchor(at_id.trim_suffix("_door")).origin
			elif Vector2(gate.x - tg.x, gate.z - tg.z).length() > 6.0:
				away = gate - tg
			away.y = 0.0
			away = away.normalized() if away.length() > 0.1 else Vector3(1, 0, 0)
			NavExt._put(player, Vector2(tg.x, tg.z) + Vector2(away.x, away.z) * 7.0, 0.0)
			NavExt._look(player, Vector2(tg.x, tg.z))
			await _wait(main, 1.2)
			BuildShots._cam(main, tg + away * 17.0 + Vector3(0, 8.0, 0), tg + Vector3(0, 1.0, 0), 55.0)
			await _wait(main, 0.4)
			await _pic(main, tag)
			BuildShots._own_view(player as Player)
		var was := "%d.%d" % [StoryState.ch, StoryState.step]
		StoryState.skip_step()
		await _wait(main, 0.8)
		if "%d.%d" % [StoryState.ch, StoryState.step] == was:
			break
	print("[story] MAP TOUR DONE fails=%d pictures=%d" % [_fails, _n])


# ---------------------------------------------------------------- what E picks at the old stall-three spot
## `--shot ext_story_diag` (yard, --oldstart): a test pickup with the old tin-box prompt stands where the tin box
## lay before (barn_site + 1.2 m, beside the ranch storage door). Prints every interactable in reach with its
## prompt, distance and score (the player's own rule), what the prompt line says, and what one E then does.
static func _diag_stall(main: Node, player: Node3D) -> void:
	var p := player as Player
	var tree := main.get_tree()
	var line := [""]
	Events.interact_prompt.connect(func(s: String) -> void: line[0] = s)
	var toasts: Array = []
	Events.toast.connect(func(s: String) -> void: toasts.append(s))
	await _wait(main, 2.0)
	if String(main.ui.open_panel) != "":
		main.ui._close_panel()
	var bs := Spots.at("barn_site")
	var old := bs + Vector3(1.2, 0, 0)
	var world := tree.get_first_node_in_group("world")
	var test := Interactable.make(world, old + Vector3(0, 0.8, 0), 3.0,
		func(_q: Node) -> String: return "E: Look under stall three",
		func(_q: Node) -> void: print("[storydiag] E ran: the TEST tin box"), "DiagTinBox")
	NavExt._put(p, Vector2(old.x + 1.4, old.z + 1.4), 0.0)
	NavExt._look(p, Vector2(old.x, old.z))
	await _wait(main, 1.2)
	p._update_interact_target()
	print("[storydiag] barn_site %s, storage spot %s, old tin spot %s, player %s" % [str(bs), str(Spots.at("parking")), str(old), str(p.global_position)])
	var fwd := -p.global_transform.basis.z
	for g in tree.get_nodes_in_group("interactable"):
		var n3 := g as Node3D
		if n3 == null or n3.global_position.distance_to(p.global_position) > 6.0:
			continue
		var to := n3.global_position - p.global_position
		to.y *= 0.5
		var r: float = n3.get("interact_radius") if n3.get("interact_radius") != null else 2.5
		print("[storydiag]   %s at %s  d=%.2f r=%.1f score=%.2f prompt='%s'" % [n3.get_path(), str(n3.global_position), to.length(), r, to.length() - fwd.dot(to.normalized()) * 0.6, String(n3.call("get_prompt", p))])
	print("[storydiag] prompt line now: '%s', target %s" % [line[0], str(p.interact_target.get_path()) if p.interact_target else "none"])
	var before_line := String(line[0])
	await _key(main, KEY_E)
	await _wait(main, 0.8)
	print("[storydiag] after ONE E: prompt line before E was '%s'; toasts %s; hands %s" % [before_line, str(toasts), str(ItemsExt.held(Net.my_id()))])
	test.queue_free()
	print("[story] DIAG DONE")


# ---------------------------------------------------------------- a new player's walk by the guidance alone
## `--shot ext_story_guide`: chapters 0 to 4 as a new player meets them. For every open line: what the objective
## line says, where the gold arrow leads, and what the E prompt says when you stand where the arrow ends. One
## "[guide]" line each; "[guide] DEAD END" when there is nothing to press there and the step is not a walk-up.
## The step is then finished with the owner's skip (the other packages' own checks play the actions).
static func _guide_walk(main: Node, player: Node3D) -> void:
	_prefix = "guide_"
	var p := player as Player
	main.ui.visible = true
	var line := [""]
	Events.interact_prompt.connect(func(s: String) -> void: line[0] = s)
	await _wait(main, 1.5)
	if String(main.ui.open_panel) != "":
		main.ui._close_panel()
	Game.minutes = 9.0 * 60.0
	var dead := 0
	var guard := 0
	while StoryState.ch <= 4 and guard < 80:
		guard += 1
		for row: Dictionary in StoryState.open_links():
			var part: Dictionary = row.part
			var link: Dictionary = row.link
			if StoryState.part_done(part):
				continue
			StoryExt.follow(String(part.id))
			await _wait(main, 0.4)
			var h := StoryExt.hud()
			var tg: Vector3 = h.get("target", Vector3.ZERO)
			var nav = StoryExt.hud_node.nav if StoryExt.hud_node != null else null
			var arrow := Vector3.ZERO
			if nav != null and is_instance_valid(nav) and nav.tracking():
				arrow = Vector3(nav.dest.x, 0.0, nav.dest.y) if nav.dest is Vector2 else nav.dest
			var tag := "c%d_s%d_%s" % [StoryState.ch, StoryState.step, String(part.id)]
			var walk_up := false
			for need: Dictionary in link.needs:
				walk_up = walk_up or String(need.k) == "reached"
			var spot := tg if tg != Vector3.ZERO else arrow
			var said := ""
			if spot != Vector3.ZERO:
				var away := Vector3(1, 0, 0)
				var gate := Spots.at("gate")
				if Vector2(gate.x - spot.x, gate.z - spot.z).length() > 4.0:
					away = (gate - spot)
				away.y = 0.0
				away = away.normalized()
				NavExt._put(p, Vector2(spot.x, spot.z) + Vector2(away.x, away.z) * 1.6, 0.0)
				NavExt._look(p, Vector2(spot.x, spot.z))
				await _wait(main, 1.0)
				p._update_interact_target()
				said = String(line[0])
				await _pic(main, tag)
			var verdict := "ok"
			if spot == Vector3.ZERO:
				verdict = "NO ARROW"
			elif said == "" and not walk_up:
				verdict = "DEAD END"
			if verdict != "ok":
				dead += 1
			print("[guide] %s %s | line '%s' | why '%s' | at '%s' | arrow %s | E there: '%s'" % [verdict, tag, String(h.get("text", "")), String(h.get("why", "")), String(link.get("at", "")), str(spot.snapped(Vector3(0.1, 0.1, 0.1))), said])
		var was := "%d.%d" % [StoryState.ch, StoryState.step]
		StoryState.skip_step()
		await _wait(main, 0.8)
		if "%d.%d" % [StoryState.ch, StoryState.step] == was:
			break
	print("[story] GUIDE WALK DONE dead_ends=%d pictures=%d" % [dead, _n])
