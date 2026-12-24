class_name StoryHud
extends Node
## The story on the play screen, for THIS player: the objective line (top left, under the clock), the one-time
## hint line, the "What now?" card (H), the "story so far" card for a late joiner, Grandpa's letter at the
## start, and the guide that keeps the nav seat's arrow and route on the open step.
## One per world. Nothing runs per picture: the screen is redrawn when the story state arrives, and one
## quarter-second timer looks after the guide, "walk up to..." steps and the hint clock.
const StoryPhotos := preload("res://scripts/ext/story/story_photos.gd")

const KEY_NOW := "story_now"       ## H (autoload/settings.gd)
const KEY_JOURNAL := "nav_tasks"   ## J (the nav seat registers it)
const PAGE_SOUND := "res://assets/audio/kenney/interface-sounds/scroll_003.ogg"
const T := preload("res://scripts/ext/story/story_theme.gd")

var ui: Node
var nav: NavHud
var talk: StoryTalk

var _obj: PanelContainer
var _tag: Label
var _line: Label
var _under: ColorRect
var _why: Label
var _list: VBoxContainer
var _hint_box: PanelContainer
var _hint: Label
var _hint_left := 0.0
var _hint_queue: Array[String] = []
var _card: PanelContainer            ## top right: "What now?" or "The story so far"
var _card_kind := ""
var _card_left := 0.0
var _snd: AudioStreamPlayer
var _tick: Timer
var _last_key := ""                  ## "ch/step/part" on screen
var _last_ch := -1
var _last_clues := -1
var _welcomed := false
var _welcome_wait := 1.2
var _letter_open := false
var _rest := Vector2.INF             ## the goal was just reached: do not point at it again until we walk off
var _reach_ms := 0
var _host_t := 0.0
var _pickups: Dictionary = {}
var _props: Dictionary = {}
var _idle := 0.0                     ## seconds since the story last moved
var _pulsed := false
var _later: Dictionary = {}          ## hint id -> seconds until it is shown


func _ready() -> void:
	name = "StoryHud"
	ui = get_tree().get_first_node_in_group("game_ui")
	nav = NavExt.hud if NavExt.ON else null
	if ui == null or not ("hud" in ui) or ui.hud == null:
		return
	_build()
	talk = StoryTalk.new()
	talk.hud_root = ui.hud
	add_child(talk)
	_snd = AudioStreamPlayer.new()
	_snd.bus = "UI"
	_snd.volume_db = -11.0
	if ResourceLoader.exists(PAGE_SOUND) and DisplayServer.get_name() != "headless":
		_snd.stream = load(PAGE_SOUND)
	add_child(_snd)
	Game.ext_changed.connect(_on_ext)
	if nav:
		nav.arrived.connect(_on_arrived)
	Events.local_player_vehicle_changed.connect(_on_vehicle)
	Events.carry_changed.connect(_on_carry)
	_tick = Timer.new()
	_tick.wait_time = 0.25
	_tick.timeout.connect(_on_tick)
	add_child(_tick)
	_tick.start()
	_after_build.call_deferred()


func _on_vehicle(v: Node) -> void:
	if v != null and not (v is Aircraft):   # a plane has its own controls (the planes seat shows them)
		hint("car")


func _on_carry(item: String) -> void:
	if item != "":
		hint("carry")


func _exit_tree() -> void:
	for c: Control in [_obj, _hint_box, _card]:
		if c != null and is_instance_valid(c):
			c.queue_free()
	StoryPeople.forget()


## Once the whole world stands (every place seat has named its spots): people and things to find.
func _after_build() -> void:
	var world := get_tree().get_first_node_in_group("world")
	StoryPeople.place_all(world)
	for id: String in StoryDefs.PICKUPS:
		var at := StoryDefs.pickup_spot(id)
		if at == Vector2.INF or world == null:
			continue
		var cid := id
		_pickups[id] = Interactable.make(world, Vector3(at.x, MapBuilder.height(at.x, at.y) + 0.8, at.y), 3.0,
			func(_p: Node) -> String:
				if StoryExt.pickup_waiting(cid):
					return String(StoryDefs.PICKUPS[cid][1])
				return "",
			func(_p: Node) -> void: StoryExt.take(cid), "StoryFind_" + id)
		# the thing itself, seen only while it waits to be found
		var prop := Toon.model(StoryDefs.MODELS + String(StoryDefs.PICKUPS[id][2]) + ".glb")
		if prop != null:
			prop.name = "StoryProp_" + id
			world.add_child(prop)
			prop.global_position = Vector3(at.x + 0.5, MapBuilder.height(at.x + 0.5, at.y) + 0.02, at.y)
			prop.rotation.y = 0.6
			if id == "late_letter_1":
				prop.rotation.x = -1.2      # dropped by the post: it leans in the snow by the mailbox
				prop.position.y += 0.03
			Toon.apply(prop, 0.0)
			prop.visible = false
			_props[id] = prop
	# the winter table and the feast: packed from ranch storage with one press at their place
	for tid: String in StoryTable.TABLES:
		var tat := StoryDefs.spot(String(StoryTable.TABLES[tid].spot))
		if tat == Vector2.INF or world == null:
			continue
		var table_id := tid
		_pickups["table_" + tid] = Interactable.make(world, Vector3(tat.x, MapBuilder.height(tat.x, tat.y) + 0.8, tat.y), 3.5,
			func(_p: Node) -> String:
				return StoryTable.prompt(table_id),
			func(_p: Node) -> void: Game.request("story_table", [table_id]), "StoryTable_" + tid)
	# Button, Grandpa's old dog: loaded at run time, so the story never depends on him
	var dog_script := load("res://scripts/ext/story/story_button.gd") as GDScript
	if world != null and dog_script != null and dog_script.can_instantiate() and not Settings.cl_bot:
		world.add_child(dog_script.new() as Node)
	refresh()


# ---------------------------------------------------------------- building the screen bits
func _build() -> void:
	var hud_root: Control = ui.hud
	# the objective line
	_obj = PanelContainer.new()
	_obj.name = "StoryObjective"
	_obj.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_obj.add_theme_stylebox_override("panel", T.hud_back())
	_obj.position = Vector2(T.OBJ_LEFT, T.OBJ_TOP)
	_obj.visible = false
	hud_root.add_child(_obj)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_obj.add_child(v)
	_tag = T.hud_label("", T.OBJ_TAG_SIZE, T.GOLD_HUD, 3)
	v.add_child(_tag)
	_line = T.hud_label("", T.OBJ_LINE_SIZE, T.CREAM, 5)
	v.add_child(_line)
	var uh := Control.new()
	uh.custom_minimum_size = Vector2(0, 3)
	uh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(uh)
	_under = ColorRect.new()
	_under.color = T.GOLD_HUD
	_under.size = Vector2(0, 2)
	_under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	uh.add_child(_under)
	_why = T.hud_label("", T.OBJ_WHY_SIZE, Color(T.CREAM, 0.78), 3)
	_why.add_theme_font_override("font", T.body())
	v.add_child(_why)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 1)
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_list)
	# the hint line
	_hint_box = PanelContainer.new()
	_hint_box.name = "StoryHint"
	_hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_box.add_theme_stylebox_override("panel", T.hud_back(12, 14, 5))
	_hint_box.visible = false
	hud_root.add_child(_hint_box)
	_hint_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_box.offset_left = 0
	_hint_box.offset_right = 0
	_hint_box.offset_top = -T.HINT_BOTTOM
	_hint_box.offset_bottom = -T.HINT_BOTTOM
	_hint = T.hud_label("", T.HINT_SIZE, T.CREAM, 4)
	_hint_box.add_child(_hint)
	# the small paper card, top right
	_card = PanelContainer.new()
	_card.name = "StoryCard"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override("panel", T.paper(14, 16))
	_card.visible = false
	hud_root.add_child(_card)
	_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_card.offset_right = -16
	_card.offset_left = -16
	_card.offset_top = 16
	_card.offset_bottom = 16


# ---------------------------------------------------------------- the objective line
func _on_ext(seat: String) -> void:
	if seat != "story":
		return
	if not Game.active:
		# a whole state is arriving (joining a friend, loading a save): that is not a page turning
		_last_key = ""
		_last_ch = -1
		_last_clues = -1
	refresh()


## The things to find and the table spots follow their spots: a place seat may name a spot again after the
## world is built (the start seat puts stall three inside its own barn). Only on a state change, never per frame.
func _follow_spots() -> void:
	for id: String in StoryDefs.PICKUPS:
		var at := StoryDefs.pickup_spot(id)
		if at == Vector2.INF:
			continue
		var it: Variant = _pickups.get(id)
		if it is Node3D and is_instance_valid(it):
			(it as Node3D).global_position = Vector3(at.x, MapBuilder.height(at.x, at.y) + 0.8, at.y)
		var pr: Variant = _props.get(id)
		if pr is Node3D and is_instance_valid(pr):
			var y := (pr as Node3D).global_position.y - MapBuilder.height((pr as Node3D).global_position.x, (pr as Node3D).global_position.z)
			(pr as Node3D).global_position = Vector3(at.x + 0.5, MapBuilder.height(at.x + 0.5, at.y) + y, at.y)
	for tid: String in StoryTable.TABLES:
		var tat := StoryDefs.spot(String(StoryTable.TABLES[tid].spot))
		var ti: Variant = _pickups.get("table_" + tid)
		if tat != Vector2.INF and ti is Node3D and is_instance_valid(ti):
			(ti as Node3D).global_position = Vector3(tat.x, MapBuilder.height(tat.x, tat.y) + 0.8, tat.y)


func refresh() -> void:
	if _obj == null or not is_inside_tree():
		return
	var h := StoryExt.hud()
	var world := get_tree().get_first_node_in_group("world")
	StoryPeople.move_if_needed(world)
	StoryPeople.refresh_marks(world)
	_follow_spots()
	for pid: String in _props:
		if is_instance_valid(_props[pid]):
			(_props[pid] as Node3D).visible = StoryExt.pickup_waiting(pid)
	if h.is_empty() or Settings.cl_bot:
		_obj.visible = false
		return
	_obj.visible = true
	_tag.text = String(h.chapter)
	var text := String(h.text)
	if text != _line.text:
		_idle = 0.0
		_pulsed = false
	_line.text = text
	# one line whenever it fits; only a line wider than the panel may wrap (a wrapping label asks for a
	# huge height until it knows its width, so it gets its width first)
	var w := _fit(_line, T.bold(), T.OBJ_LINE_SIZE)
	_why.text = String(h.why)
	_why.visible = _why.text != ""
	_fit(_why, T.body(), T.OBJ_WHY_SIZE)
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var checklist: Array = h.get("checklist", [])
	for row: Array in checklist:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 7)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(T.Tick.new(bool(row[1]), false, 15.0))
		var l := T.hud_label(String(row[0]), T.OBJ_CHECK_SIZE, Color(T.CREAM, 0.6 if bool(row[1]) else 0.95), 3)
		l.add_theme_font_override("font", T.body())
		hb.add_child(l)
		_list.add_child(hb)
	_list.visible = not checklist.is_empty()
	_obj.size = Vector2.ZERO
	_obj.reset_size.call_deferred()
	var key := "%d/%d/%s" % [StoryState.ch, StoryState.step, String(h.get("part", ""))]
	if key != _last_key:
		var first := _last_key == ""
		_last_key = key
		_rest = Vector2.INF
		_idle = 0.0
		_pulsed = false
		if not first:
			_page_turn(w)
			if checklist.size() > 0 and Net.players.size() > 1:
				hint("list")
	if StoryState.ch != _last_ch:
		var was := _last_ch
		_last_ch = StoryState.ch
		if was >= 0 and StoryState.ch == was + 1:
			_chapter_turn(was)
	if StoryState.clues.size() != _last_clues:
		var had := _last_clues
		_last_clues = StoryState.clues.size()
		if had >= 0 and StoryState.clues.size() > had:
			var id := String(StoryState.clues[StoryState.clues.size() - 1])
			if id == "letter_0":
				hint("notes")
			else:
				Events.toast.emit("New in the journal: %s  (J, then Notes)" % String(StoryTexts.note(id).get("title", "a note")))


## Give a play-screen label the width of its words, up to the panel's width; past that it wraps.
func _fit(l: Label, f: Font, font_size: int) -> float:
	var w := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 10.0
	if w <= T.OBJ_MAX_W:
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.custom_minimum_size.x = 0.0
	else:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = T.OBJ_MAX_W
	return minf(w, T.OBJ_MAX_W)


## A new objective: a soft page-turn sound and a gold line under it for two seconds. Never a pop-up.
func _page_turn(w: float) -> void:
	if _snd and _snd.stream and not Settings.cl_bot:
		_snd.pitch_scale = randf_range(0.95, 1.05)
		_snd.play()
	_under.size = Vector2(0, 2)
	_under.modulate.a = 1.0
	var tw := _under.create_tween()
	tw.tween_property(_under, "size:x", w, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(T.OBJ_UNDERLINE_SEC)
	tw.tween_property(_under, "modulate:a", 0.0, 0.5)


## The ending: Grandpa's porch letter opens for everyone a moment after the Star is lit (not over a talk).
func _ending_letter() -> void:
	await get_tree().create_timer(4.0).timeout
	var ui := StoryExt._ui()
	if ui == null or String(ui.get("open_panel")) != "" or (talk != null and talk.is_open()):
		return
	StoryJournal.note_card(ui, "story_note", "porch_letter", "Keep it in the journal   (E)")


func _chapter_turn(done_i: int) -> void:
	var c := StoryDefs.chapter(done_i)
	if c.is_empty():
		return
	StoryPhotos.take(self, done_i)
	# a short banner (it shares the top of the screen with the objective line); the reward is a note
	if StoryState.finished():
		Events.big_message.emit("The Winter Star is lit", "Chapter %d  -  %s  -  done" % [done_i, String(c.title)])
		_ending_letter.call_deferred()
	else:
		Events.big_message.emit("%s  -  done" % String(c.title), "Next: chapter %d, %s" % [StoryState.ch, String(StoryDefs.chapter(StoryState.ch).title)])
	if String(c.get("reward", "")) != "":
		Events.toast.emit(String(c.reward))
	if StoryState.ch == 1:
		hint("wheel")
		hint("dog")


# ---------------------------------------------------------------- hints (once per player, never again)
func hint(id: String) -> void:
	if _hint == null or not StoryTexts.HINTS.has(id) or Settings.hint_seen(id) or Settings.cl_bot:
		return
	Settings.mark_hint(id)
	if _hint_left > 0.0:
		_hint_queue.append(id)
		return
	_show_hint(id)


func _show_hint(id: String) -> void:
	_hint.text = String(StoryTexts.HINTS[id])
	# above the talk card while somebody is talking, else just above the E prompt
	var up := T.HINT_BOTTOM + (190.0 if talk != null and talk.is_open() else 0.0)
	_hint_box.offset_top = -up
	_hint_box.offset_bottom = -up
	_hint_box.visible = true
	_hint_box.modulate.a = 0.0
	_hint_box.reset_size()
	_hint_box.create_tween().tween_property(_hint_box, "modulate:a", 1.0, 0.25)
	_hint_left = T.HINT_SEC


# ---------------------------------------------------------------- the quarter-second look
func _on_tick() -> void:
	var dt := _tick.wait_time
	if _hint_left > 0.0:
		_hint_left -= dt
		var up := T.HINT_BOTTOM + (190.0 if talk != null and talk.is_open() else 0.0)
		if not is_equal_approx(_hint_box.offset_bottom, -up):   # a talk card opened under the hint: lift it
			_hint_box.offset_top = -up
			_hint_box.offset_bottom = -up
		if _hint_left <= 0.0:
			_hint_box.visible = false
			if not _hint_queue.is_empty():
				_show_hint(_hint_queue.pop_front())
	if _card_left > 0.0:
		_card_left -= dt
		if _card_left <= 0.0:
			_hide_card()
	for hid: String in _later.keys():
		_later[hid] = float(_later[hid]) - dt
		if float(_later[hid]) <= 0.0:
			_later.erase(hid)
			hint(hid)
	_host_t += dt
	if _host_t >= 1.0:
		_host_t = 0.0
		StoryState.tick_host()
	var p := StoryGuide.me()
	if p == null or not Game.active or ui == null or not bool(ui.in_game):
		return
	if not _welcomed:
		_welcome_wait -= dt
		if _welcome_wait <= 0.0 and String(ui.open_panel) == "":
			_welcome()
	_guide(p)
	_reach()
	# nothing nags: if the step has not moved for three minutes and the goal is near, the arrow pulses once
	_idle += dt
	if not _pulsed and _idle >= 180.0 and nav != null and is_instance_valid(nav) and nav.dest_id == "story" and nav.pos.distance_to(nav.dest) < 150.0:
		_pulsed = true
		if is_instance_valid(NavExt.arrow):
			NavExt.arrow.pulse = 1.0
	if talk:
		talk.tick(p)


## First seconds in the world: Grandpa's letter on a new ranch, "the story so far" on one already under way.
func _welcome() -> void:
	_welcomed = true
	if Settings.cl_bot or Settings.cl_flow or (Settings.cl_shot != "" and not Settings.cl_shot.begins_with("ext_story")):
		return
	if StoryState.waiting_for("read", "letter_0"):
		open_letter()
	elif StoryState.ch > 0 or StoryState.step > 0:
		show_so_far()


func open_letter() -> void:
	if _letter_open:
		return
	_letter_open = true
	var v := StoryJournal.note_card(ui, "story_letter", "letter_0", "Fold it away   (E)")
	if v == null:
		_letter_open = false
		return
	v.tree_exiting.connect(_letter_closed)


func _letter_closed() -> void:
	if not _letter_open:
		return
	_letter_open = false
	Game.request("story_read", ["letter_0"])
	hint("walk")
	_later["journal"] = 9.0


# ---------------------------------------------------------------- the guide (arrow and route to the step)
func _guide(p: Player) -> void:
	if nav == null or not is_instance_valid(nav):
		return
	var ours := nav.dest_id == "story"
	if Settings.cl_bot or StoryState.finished():
		if ours:
			nav.stop()
		return
	if nav.tracking() and not ours:
		return                       # the player is following something of their own: their choice wins
	var row := StoryGuide.focus_row()
	if row.is_empty():
		if ours:
			nav.stop()
		return
	var t := StoryGuide.target(row)
	var at: Vector2 = t.pos
	if at == Vector2.INF:
		if ours:
			nav.stop()
		return
	if _rest != Vector2.INF:
		if _rest.distance_to(at) < 4.0 and nav.pos.distance_to(_rest) < 14.0:
			return
		_rest = Vector2.INF
	if not ours or nav.dest.distance_to(at) > 3.0 or nav.dest_title != String(t.title):
		nav.track("story", String(t.title), at)
	if p.seat_vehicle == null and _last_key != "" and not Settings.hint_seen("walk") and not _letter_open and _welcomed:
		hint("walk")


func _on_arrived(id: String, _title: String, at: Vector2) -> void:
	if id == "story":
		_rest = at


## "Walk up to the cabin": this player stands at the place, so tell the host (who checks it).
func _reach() -> void:
	var now := Time.get_ticks_msec()
	if now - _reach_ms < 1500:
		return
	var here := StoryGuide.my_pos()
	if here == Vector2.INF:
		return
	for row: Dictionary in StoryState.open_links():
		var link: Dictionary = row.link
		var needs: Array = link.needs
		for ni in needs.size():
			if String(needs[ni].k) != "reached" or StoryState.have(row.part, int(row.li), ni) >= int(needs[ni].n):
				continue
			var at := StoryDefs.spot(String(needs[ni].t))
			if at != Vector2.INF and here.distance_to(at) <= float(link.get("r", StoryExt.REACH_R)):
				_reach_ms = now
				Game.request("story_reach", [String(needs[ni].t)])
				return


# ---------------------------------------------------------------- cards, top right
func _fill_card(kind: String, title: String, rows: Array, foot: String, secs: float, width: float) -> void:
	for c in _card.get_children():
		_card.remove_child(c)
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(v)
	v.add_child(T.label(title, T.HEAD_SIZE, T.INK, T.hand()))
	v.add_child(T.rule(T.GOLD, 2.0))
	for row: Array in rows:
		if String(row[0]) != "":
			v.add_child(T.label(String(row[0]).to_upper(), 12, T.DIM, T.bold()))
		v.add_child(T.label(String(row[1]), T.BODY_SIZE - 1, T.INK, T.body(), width))
	if foot != "":
		v.add_child(T.rule())
		v.add_child(T.label(foot, T.SMALL_SIZE, T.DIM, T.body(), width))
	_card_kind = kind
	_card_left = secs
	_card.visible = true
	_place_card()
	_place_card.call_deferred()      # wrapped words know their height one frame later
	_card.modulate.a = 0.0
	_card.create_tween().tween_property(_card, "modulate:a", 1.0, 0.2)


## Top right, 16 px from both edges, as wide and tall as its words (set both edges: a resize must never push
## it off the screen).
func _place_card() -> void:
	if _card == null or not is_instance_valid(_card):
		return
	var m := _card.get_combined_minimum_size()
	_card.offset_right = -16.0
	_card.offset_left = -16.0 - m.x
	_card.offset_top = 16.0
	_card.offset_bottom = 16.0 + m.y


func _hide_card() -> void:
	_card_kind = ""
	_card_left = 0.0
	if _card.visible:
		var tw := _card.create_tween()
		tw.tween_property(_card, "modulate:a", 0.0, 0.25)
		tw.tween_callback(func() -> void: _card.visible = _card_kind != "")


## "What now?": three lines for five seconds. H again while it shows: back to the story.
func what_now() -> void:
	if _card_kind == "now":
		back_to_story()
		_hide_card()
		return
	var foot := "H again: point me at the story.   J: the journal."
	_fill_card("now", "What now?", StoryGuide.what_now(), foot, T.NOW_SEC, T.NOW_W)


func back_to_story() -> void:
	if nav and is_instance_valid(nav) and nav.tracking() and nav.dest_id != "story":
		nav.stop()
	_rest = Vector2.INF
	Events.toast.emit("Back to the story.")


## For a friend who joins late (and for everyone when a saved ranch is loaded).
func show_so_far() -> void:
	var rows: Array = []
	var from := maxi(0, mini(StoryState.ch, StoryDefs.count()) - 3)
	for ci in range(from, mini(StoryState.ch, StoryDefs.count())):
		rows.append(["", String(StoryDefs.chapter(ci).recap)])
	if rows.is_empty():
		rows.append(["", "Grandpa Barnaby has been gone a whole winter. His letter left you his run-down ranch."])
	var h := StoryExt.hud()
	if not h.is_empty():
		rows.append(["Now", String(h.text)])
	_fill_card("sofar", "The story so far", rows, "The gold arrow shows the way.   J: the journal.", 16.0, T.SOFAR_W)


# ---------------------------------------------------------------- keys
func _unhandled_input(event: InputEvent) -> void:
	if ui == null or not Game.active or not bool(ui.in_game):
		return
	if event.is_action_pressed(KEY_NOW) and String(ui.open_panel) == "" and not (event is InputEventKey and (event as InputEventKey).echo):
		var p := StoryGuide.me()
		if p != null and p.seat_vehicle == null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			what_now()
			get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if ui == null:
		return
	var panel := String(ui.open_panel)
	# a wave (G) calls Button; the wave itself is the player's (this only listens)
	if panel == "" and event.is_action_pressed("emote_wave") and not (event is InputEventKey and (event as InputEventKey).echo) 			and Game.active and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var me := StoryGuide.me()
		if me != null and me.seat_vehicle == null:
			Game.request("story_dog", [])
	if panel == "story_letter" or panel == "story_note":
		if event.is_action_pressed("interact"):
			ui._close_panel()
			get_viewport().set_input_as_handled()
	elif panel == StoryJournal.PANEL:
		if event.is_action_pressed(KEY_JOURNAL) and not (get_viewport().gui_get_focus_owner() is LineEdit):
			ui._close_panel()
			get_viewport().set_input_as_handled()
	elif panel == "" and talk != null and talk.is_open() and event.is_action_pressed("interact"):
		talk.next()
		get_viewport().set_input_as_handled()
