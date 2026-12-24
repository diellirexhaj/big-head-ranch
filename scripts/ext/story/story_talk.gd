class_name StoryTalk
extends Node
## Talk cards: a paper card at the bottom of the play screen with the person's name, where they belong, and
## two to four lines shown one at a time. E turns the page; walking away puts the card down.
## The player keeps the mouse and can still look around: a talk never locks anybody in place.
## Whoever starts the talk sees it; if it moves the story on, the host is told when the last line is read.

const T := preload("res://scripts/ext/story/story_theme.gd")
const WALK_OFF := 7.0

var hud_root: Control
var _box: PanelContainer
var _name: Label
var _role: Label
var _text: Label
var _foot: Label
var _who := ""
var _lines: Array = []
var _i := 0
var _counts := false
var _at := Vector3.INF
var _turn_ms := 0


func _exit_tree() -> void:
	if _box != null and is_instance_valid(_box):
		_box.queue_free()


func is_open() -> bool:
	return _box != null and _box.visible


func _build() -> void:
	_box = PanelContainer.new()
	_box.name = "StoryTalkCard"
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_stylebox_override("panel", T.paper(14, 18))
	_box.visible = false
	hud_root.add_child(_box)
	_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_box.offset_left = 0
	_box.offset_right = 0
	_box.offset_top = -T.TALK_BOTTOM
	_box.offset_bottom = -T.TALK_BOTTOM
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	_name = T.label("", T.TALK_NAME_SIZE, T.INK, T.hand())
	head.add_child(_name)
	_role = T.label("", T.SMALL_SIZE, T.DIM, T.body())
	_role.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(_role)
	v.add_child(T.rule(T.GOLD, 2.0))
	_text = T.label("", T.TALK_LINE_SIZE, T.INK, T.body(), T.TALK_W)
	_text.custom_minimum_size.y = 62
	v.add_child(_text)
	_foot = T.label("", T.SMALL_SIZE, T.DIM, T.bold())
	_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(_foot)


## Show lines of a person again (the pause menu's "replay the last talk"): nothing is sent to the host.
func open_lines(who: String, lines: Array) -> void:
	if hud_root == null or lines.is_empty():
		return
	if _box == null:
		_build()
	_who = who
	_lines = lines
	_counts = false
	_i = 0
	_at = Vector3.INF
	var row: Dictionary = StoryPeople.PEOPLE.get(who, {})
	_name.text = String(row.get("name", who.capitalize()))
	_role.text = String(row.get("role", ""))
	_box.visible = true
	_box.modulate.a = 1.0
	_show()
	_turn_ms = Time.get_ticks_msec()


## Start a talk with a person (or turn the page when their card is already up).
func open(who: String) -> void:
	if hud_root == null:
		return
	if is_open() and _who == who:
		next()
		return
	if _box == null:
		_build()
	var card := StoryPeople.card(who)
	_who = who
	_lines = card.lines
	_counts = bool(card.counts)
	if String(card.key) == "hattie_venison" and not StoryExt.can_give("venison"):
		_lines = StoryTexts.TALKS["hattie_venison_no"]
		_counts = false
	_i = 0
	_at = StoryPeople.pos(who)
	var row: Dictionary = StoryPeople.PEOPLE.get(who, {})
	_name.text = String(row.get("name", who.capitalize()))
	_role.text = String(row.get("role", ""))
	_box.visible = true
	_box.modulate.a = 0.0
	_box.create_tween().tween_property(_box, "modulate:a", 1.0, 0.15)
	_show()
	_turn_ms = Time.get_ticks_msec()
	UIJuice.sfx_open()
	var hud := get_parent() as StoryHud
	if hud:
		hud.hint("talk")
	print("[story] talk: %s (%d lines%s)" % [who, _lines.size(), ", moves the story" if _counts else ""])


func _show() -> void:
	_text.text = String(_lines[_i]) if _i < _lines.size() else ""
	var last := _i >= _lines.size() - 1
	_foot.text = ("E   %s        %d / %d" % ["goodbye" if last else "go on", _i + 1, _lines.size()])
	_box.reset_size()


func next() -> void:
	if not is_open():
		return
	var now := Time.get_ticks_msec()
	if now - _turn_ms < 180:
		return                      # one press, one page
	_turn_ms = now
	_i += 1
	if _i >= _lines.size():
		var who := _who
		var counts := _counts
		close()
		if counts:
			Game.request("story_talk", [who])
		_open_shop_after(who)
		return
	if UIJuice.inst:
		UIJuice.inst.play_click()
	_show()


## A person who sells what the open step asks you to buy (Gus at the market): his shop opens after his card.
func _open_shop_after(who: String) -> void:
	for row: Dictionary in StoryState.open_links():
		var link: Dictionary = row.link
		if String(link.get("talk", "")) == who and String(link.get("shop", "")) != "":
			var ui := StoryExt._ui()
			if ui != null and ui.has_method("open_shop"):
				ui.open_shop(String(link.shop))
			return


func close() -> void:
	if _box:
		_box.visible = false
	_who = ""


## Walking away ends the talk (it can be started again; nothing is lost).
func tick(p: Player) -> void:
	if is_open() and _at != Vector3.INF and p.global_position.distance_to(_at) > WALK_OFF:
		close()
