class_name SocialBag
extends Node3D
## The heavy bag in Snowglove Gym (social seat): a one-minute score game for one player, with its own board
## of the five best (host-kept, saved). The game itself runs on the player's own PC (nothing to decide
## between friends); the score goes to the host at the end, which checks it is possible and pins it up.
## Jab (left mouse) +1, hook (hold right mouse) +3, jab-jab-hook in a row +5 more. Punches tire you like
## in the ring.

const UiKit := preload("res://scripts/ui/ui_kit.gd")

static var inst: SocialBag = null
static var board: Array = []          # [[name, score], ...] best first (every PC, sent by the host)
static var running := false

static var secs := 60.0             # a game on the bag (picture tours may make it shorter)
const MAX_SCORE := 400
const NEAR := 4.0

var _pivot: Node3D
var _board_label: Label3D
var _t := 0.0
var _score := 0
var _stam := 100.0
var _since := 9.0
var _cd := 0.0
var _chain: Array = []
var _hook_down := -1.0
var _hook_sent := false
var _swing := 0.0
var _swing_v := 0.0
var _layer: CanvasLayer
var _label: Label
var _bar: ProgressBar
var stand_at := Vector3.ZERO


func setup(parent: Node3D, at: Vector3, yaw: float) -> void:
	name = "SocialBag"
	inst = self
	parent.add_child(self)
	global_position = at
	rotation.y = yaw
	_pivot = Node3D.new()
	_pivot.position = Vector3(0, SocialBoxBuild.HALL.y - 0.5, 0)
	add_child(_pivot)
	var st := Props.vc_begin()
	Props.vc_beam(st, Vector3.ZERO, Vector3(0, -(SocialBoxBuild.HALL.y - 2.85), 0), 0.03, Color("#6b6b6b"))
	SocialBoxBuild._cyl(st, Vector3(0, 1.45 - (SocialBoxBuild.HALL.y - 0.5), 0), 0.32, 1.8, Color("#7a2e25"))
	SocialBoxBuild._cyl(st, Vector3(0, 2.35 - (SocialBoxBuild.HALL.y - 0.5), 0), 0.33, 0.08, Color("#2b2522"))
	SocialBoxBuild._cyl(st, Vector3(0, 0.55 - (SocialBoxBuild.HALL.y - 0.5), 0), 0.33, 0.08, Color("#2b2522"))
	Props.vc_commit(st, _pivot, 0.0, 80.0, false)
	Props.collider_box(Vector3(0.7, 1.8, 0.7), Transform3D(Basis(), Vector3(0, 1.45, 0)), self)
	stand_at = global_transform * Vector3(0, 0.1, 1.15)
	Interactable.make(self, global_transform * Vector3(0, 1.2, 0.9), 1.8, _prompt, _press, "HeavyBagUse")
	_board_label = SocialBoxBuild._label(self, "", Vector3(-1.3, 2.2, 0.2), 0.0, 34, Color("#3b2a20"))
	_board_label.outline_size = 0
	var st2 := Props.vc_begin()
	Props.vc_box(st2, Vector3(1.4, 1.2, 0.05), Transform3D(Basis(), Vector3(-1.3, 2.15, 0.12)), Color("#efe2c4"))
	Props.vc_box(st2, Vector3(1.5, 1.3, 0.04), Transform3D(Basis(), Vector3(-1.3, 2.15, 0.1)), Color("#9c6f45"))
	Props.vc_commit(st2, self, 0.0, 60.0, false)
	show_board()
	set_process(false)


func show_board() -> void:
	if _board_label == null:
		return
	var t := "HEAVY BAG\none minute\n"
	for i in mini(5, board.size()):
		t += "\n%d. %s  %d" % [i + 1, String(board[i][0]), int(board[i][1])]
	if board.is_empty():
		t += "\n(no scores yet)"
	_board_label.text = t


func _prompt(p: Node) -> String:
	var pl := p as Player
	if pl == null or running or SocialBox.is_boxer(pl.peer_id):
		return ""
	var best := ("   best: %s %d" % [String(board[0][0]), int(board[0][1])]) if not board.is_empty() else ""
	return "E - one minute on the heavy bag%s" % best


func _press(p: Node) -> void:
	var pl := p as Player
	if pl == null or not pl.is_local or running or pl.carrying != "":
		return
	start(pl)


func start(pl: Player) -> void:
	running = true
	_t = secs
	_score = 0
	_stam = 100.0
	_since = 9.0
	_chain.clear()
	pl.global_position = stand_at
	var to := global_position - pl.global_position
	pl._facing = atan2(-to.x, -to.z)
	pl._yaw = pl._facing
	_ui(true)
	set_process(true)
	SoundDirector.at("church_bell", global_position + Vector3(0, 2, 0), -6.0, 1.7)


func _ui(on: bool) -> void:
	if on and _layer == null:
		_layer = CanvasLayer.new()
		_layer.layer = 6
		add_child(_layer)
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UiKit.panel_box())
		pc.set_anchors_preset(Control.PRESET_CENTER_TOP)
		pc.offset_left = -UiKit.px(220)
		pc.offset_right = UiKit.px(220)
		pc.offset_top = UiKit.px(14)
		_layer.add_child(pc)
		var v := VBoxContainer.new()
		pc.add_child(v)
		_label = UiKit.label("", UiKit.T_SECTION, UiKit.INK, "head")
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(_label)
		_bar = ProgressBar.new()
		_bar.max_value = 100.0
		_bar.show_percentage = false
		_bar.custom_minimum_size = Vector2(0, UiKit.px(12))
		_bar.add_theme_stylebox_override("background", UiKit.box(UiKit.PAPER3, UiKit.LINE, 1, UiKit.px(6)))
		_bar.add_theme_stylebox_override("fill", UiKit.box(UiKit.GOLD, UiKit.GOLD_DARK, 1, UiKit.px(6)))
		v.add_child(_bar)
		var k := UiKit.label("Left mouse jab +1   hold Right mouse hook +3   jab, jab, hook +5", UiKit.T_SMALL, UiKit.INK2)
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(k)
	if _layer:
		_layer.visible = on


func _process(delta: float) -> void:
	# the bag swings back to rest after each blow
	_swing_v += (-_swing * 30.0 - _swing_v * 3.0) * delta
	_swing += _swing_v * delta
	_pivot.rotation.x = _swing
	if not running:
		if absf(_swing) < 0.002 and absf(_swing_v) < 0.01:
			set_process(false)
		return
	var pl := get_tree().get_first_node_in_group("local_player") as Player
	if pl == null or pl.global_position.distance_to(stand_at) > NEAR:
		_end(pl, false)
		return
	_t -= delta
	_cd -= delta
	_since += delta
	_stam = SocialBoxRules.regen(_stam, delta, false, _since)
	if _hook_down >= 0.0:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_hook_down += delta
			if _hook_down >= SocialBoxRules.HOOK_HOLD and not _hook_sent:
				_hook_sent = true
				_hit(pl, "hook")
		else:
			if not _hook_sent:
				_hit(pl, "jab")
			_hook_down = -1.0
	_label.text = "Heavy bag   %d   score %d" % [ceili(maxf(_t, 0.0)), _score]
	_bar.value = _stam
	if _t <= 0.0:
		_end(pl, true)


func _unhandled_input(event: InputEvent) -> void:
	if not running or not (event is InputEventMouseButton) or not event.pressed:
		return
	var pl := get_tree().get_first_node_in_group("local_player") as Player
	if pl == null or pl.ui_blocked():
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_LEFT:
		_hit(pl, "jab")
		get_viewport().set_input_as_handled()
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_hook_down = 0.0
		_hook_sent = false
		get_viewport().set_input_as_handled()


func _hit(pl: Player, kind: String) -> void:
	if _cd > 0.0 or not SocialBoxRules.can_throw(kind, _stam):
		return
	_cd = SocialBoxRules.cooldown(kind)
	_stam = maxf(0.0, _stam - SocialBoxRules.cost(kind))
	_since = 0.0
	var pts := 3 if kind == "hook" else 1
	_chain.append(kind)
	if _chain.size() > 3:
		_chain.pop_front()
	if _chain == ["jab", "jab", "hook"]:
		pts += 5
		_chain.clear()
		if SocialBox.inst:
			SocialBox.inst._word(global_position + Vector3(0, 2.4, 0), "COMBO!", Color("#ffe08a"))
	_score += pts
	_swing_v += -(1.2 if kind == "hook" else 0.6)
	var pose: SocialBoxPose = SocialBox.inst._poses.get(pl.peer_id) if SocialBox.inst else null
	if pose:
		pose.throw(kind)
	elif pl.rig:
		pl.rig.play_emote("shove")
	SoundDirector.at("punch_big" if kind == "hook" else "punch", global_position + Vector3(0, 1.4, 0), -2.0, 0.8 if kind == "hook" else 1.0)


func _end(pl: Player, finished: bool) -> void:
	running = false
	_ui(false)
	if finished and pl:
		SoundDirector.at("church_bell", global_position + Vector3(0, 2, 0), -6.0, 1.7)
		Events.toast.emit("Heavy bag: %d points!" % _score)
		Game.request("social_bag", [_score])


## Host: a player's score at the end of a minute.
static func host_score(peer: int, score: int) -> void:
	if inst == null or not is_instance_valid(inst) or score < 0 or score > MAX_SCORE:
		return
	var p := Game._player_node(peer)
	if p == null or p.global_position.distance_to(inst.global_position) > NEAR + 3.0:
		return
	board.append([Net.player_name(peer), score])
	board.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	board = board.slice(0, 5)
	Game.ext_sync("social")
	inst.show_board()


static func clean_board(v: Variant) -> Array:
	var out: Array = []
	if v is Array:
		for r: Variant in v:
			if r is Array and (r as Array).size() == 2 and out.size() < 5:
				out.append([str(r[0]).left(32), clampi(int(r[1]), 0, MAX_SCORE)])
	return out
