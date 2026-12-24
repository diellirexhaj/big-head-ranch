class_name WheelKeys
extends Node
## The keys of the radial wheel (ART_UI_PLAN 7.1), under the play-screen UI (GameUI adds it).
## Q (pad: D-pad right): a tap swaps back to the last thing you held; held 180 ms the wheel opens; letting go
## takes the picked thing. While it is open the mouse (or right stick) picks, 1 - 8 jump to a slice, the mouse
## wheel (or LB / RB) steps through the slice's things, left click takes, right click / Esc / pad B close
## without a change. You keep walking; the camera does not turn; the game never pauses.
## Y (the old "next piece of gear") is folded in: the Weapons slice has every piece. The number keys stay as
## pocket shortcuts (GameUI). Nothing runs while the wheel is closed.

const HOLD_MS := 180
const G_HOLD_MS := 450   # hold G on a friend this long: ask to trade (a tap stays the items seat's give / wave)

static var is_open := false   # read by the player: no camera turn, no snowball while the wheel is open

var ui: Node = null
var wheel: RadialWheel = null
var _q_serial := 0
var _q_down := false
var _g_serial := 0
var _g_down := false
var _g_friend := 0


func _ready() -> void:
	set_process(false)
	# Y used to step through the toy gear; the wheel's Weapons slice does that now
	if InputMap.has_action("combat_gear"):
		InputMap.action_erase_events("combat_gear")
	else:
		InputMap.add_action("combat_gear", 0.2)   # registered empty, so the combat seat does not bind Y again
	# the trade paper follows the host's trade state; open cards redraw when what they show changes
	Game.ext_changed.connect(func(seat: String) -> void:
		if seat == "social":
			_trade_changed())
	Game.backpack_changed.connect(func(peer: int) -> void:
		if peer == Net.my_id() and _panel() == "trade":
			_trade_changed())
	Game.carry_changed_for.connect(func(peer: int, _i: String) -> void:
		if peer == Net.my_id() and _panel() == "inventory" and ui:
			ui._inv_changed())
	Events.inventory_changed.connect(func() -> void:
		if _panel() == "inventory" and ui:
			ui._inv_changed())


func _panel() -> String:
	return String(ui.get("open_panel")) if ui else ""


func _trade_changed() -> void:
	if ui == null:
		return
	var t := SocialTrade.of(Net.my_id())
	if t.is_empty():
		if _panel() == "trade":
			ui._close_panel()
		return
	if _panel() in ["", "trade"]:
		if wheel:
			close_wheel(false)
		TradeWindow.open(ui, t)


static func local_player() -> Player:
	var t := Engine.get_main_loop() as SceneTree
	return t.get_first_node_in_group("local_player") as Player if t else null


func _can_open() -> bool:
	var p := local_player()
	if p == null or p.is_bot or p.state != "walk" or p.seat_vehicle != null or p.ui_blocked():
		return false
	if p.build and p.build.active:
		return false
	if ui and String(ui.get("open_panel")) != "":
		return false
	return true


func _input(event: InputEvent) -> void:
	if wheel != null:
		_wheel_input(event)
		return
	if _panel() == "inventory" and event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		var bi := (event as InputEventJoypadButton).button_index
		if bi == JOY_BUTTON_LEFT_SHOULDER or bi == JOY_BUTTON_RIGHT_SHOULDER:   # pad: LB / RB change the tab
			get_viewport().set_input_as_handled()
			BackpackScreen.tab = wrapi(BackpackScreen.tab + (1 if bi == JOY_BUTTON_RIGHT_SHOULDER else -1), 0, BackpackScreen.TABS.size())
			BackpackScreen.picked = "hands" if BackpackScreen.tab == 0 else ""
			BackpackScreen.open(ui)
			return
	if _panel() == "trade" and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		Game.request("social_trade_close")
		ui._close_panel()
		return
	if event.is_action_pressed("emote_wave") and not event.is_echo() and SocialExt.ON:
		var p := local_player()
		if p and not p.is_bot and p.state == "walk" and p.seat_vehicle == null and not p.ui_blocked() and _panel() == "":
			var f := ItemsCarry.friend_near(p, SocialTrade.REACH)
			if f:
				get_viewport().set_input_as_handled()
				_g_down = true
				_g_friend = f.peer_id
				_g_serial += 1
				var gs := _g_serial
				get_tree().create_timer(G_HOLD_MS / 1000.0).timeout.connect(func() -> void:
					if gs == _g_serial and _g_down:
						_g_down = false
						Game.request("social_trade_ask", [_g_friend]))
		return
	if event.is_action_released("emote_wave") and _g_down:
		_g_down = false
		_g_serial += 1
		get_viewport().set_input_as_handled()
		var p2 := local_player()
		if p2 and p2.state == "walk" and not ItemsCarry.try_give(p2):   # a tap: the old G (hand over what you hold, or wave)
			p2._emote("wave")
		return
	if event.is_action_pressed("wheel") and not event.is_echo():
		if not _can_open():
			return
		get_viewport().set_input_as_handled()
		_q_down = true
		_q_serial += 1
		var serial := _q_serial
		get_tree().create_timer(HOLD_MS / 1000.0).timeout.connect(func() -> void:
			if serial == _q_serial and _q_down and wheel == null and _can_open():
				open_wheel())
	elif event.is_action_released("wheel") and _q_down:
		_q_down = false
		_q_serial += 1
		get_viewport().set_input_as_handled()
		WheelItems.swap_last(local_player())


func open_wheel(instant: bool = false) -> void:
	if wheel != null:
		return
	wheel = RadialWheel.new()
	wheel.name = "RadialWheel"
	# on top of the play screen's root control, so it fills the window and hides with the UI
	var hud: Variant = ui.get("hud") if ui else null
	var host: Node = (hud as Control).get_parent() if hud is Control else self
	host.add_child(wheel)
	wheel.setup(Net.my_id(), instant)
	is_open = true
	set_process(true)
	if not Game.backpack_changed.is_connected(_on_changed):
		Game.backpack_changed.connect(_on_changed)
		Game.carry_changed_for.connect(_on_carry)
		Game.ext_changed.connect(_on_ext)


## take = false: closed without a change.
func close_wheel(take: bool) -> void:
	if wheel == null:
		return
	var e := wheel.picked_entry() if take else {}
	wheel.queue_free()
	wheel = null
	is_open = false
	_q_down = false
	set_process(false)
	if Game.backpack_changed.is_connected(_on_changed):
		Game.backpack_changed.disconnect(_on_changed)
		Game.carry_changed_for.disconnect(_on_carry)
		Game.ext_changed.disconnect(_on_ext)
	if not e.is_empty():
		WheelItems.take(local_player(), String(e.key))


func _on_changed(peer: int) -> void:
	if wheel and peer == Net.my_id():
		wheel.refresh()


func _on_carry(peer: int, _item: String) -> void:
	_on_changed(peer)


func _on_ext(seat: String) -> void:
	if wheel and seat == "combat":
		wheel.refresh()


func _wheel_input(event: InputEvent) -> void:
	var vp := get_viewport()
	if event is InputEventMouseMotion:
		wheel.feed_mouse((event as InputEventMouseMotion).relative)
		vp.set_input_as_handled()
	elif event.is_action_released("wheel"):
		vp.set_input_as_handled()
		close_wheel(true)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		vp.set_input_as_handled()
		if not mb.pressed:
			return
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				wheel.step_sub(-1)
			MOUSE_BUTTON_WHEEL_DOWN:
				wheel.step_sub(1)
			MOUSE_BUTTON_LEFT:
				close_wheel(true)
			MOUSE_BUTTON_RIGHT:
				close_wheel(false)
	elif event is InputEventKey and (event as InputEventKey).pressed and not event.is_echo():
		var ke := event as InputEventKey
		var kc: int = ke.physical_keycode if ke.physical_keycode != 0 else ke.keycode
		if kc >= KEY_1 and kc <= KEY_8:
			wheel.jump_slice(kc - KEY_1)
			vp.set_input_as_handled()
		elif kc >= KEY_KP_1 and kc <= KEY_KP_8:
			wheel.jump_slice(kc - KEY_KP_1)
			vp.set_input_as_handled()
		elif kc == KEY_ESCAPE:
			vp.set_input_as_handled()
			close_wheel(false)
		elif not (event.is_action("move_forward") or event.is_action("move_back") or event.is_action("move_left") or event.is_action("move_right") or event.is_action("sprint") or event.is_action("jump")):
			vp.set_input_as_handled()   # no other key acts while the wheel is open
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		var jb := event as InputEventJoypadButton
		match jb.button_index:
			JOY_BUTTON_B:
				vp.set_input_as_handled()
				close_wheel(false)
			JOY_BUTTON_LEFT_SHOULDER:
				vp.set_input_as_handled()
				wheel.step_sub(-1)
			JOY_BUTTON_RIGHT_SHOULDER:
				vp.set_input_as_handled()
				wheel.step_sub(1)
			JOY_BUTTON_A:
				pass   # jump: you keep moving
			_:
				vp.set_input_as_handled()


func _process(_delta: float) -> void:
	if wheel == null:
		set_process(false)
		return
	var p := local_player()
	if p == null or p.state != "walk" or p.seat_vehicle != null or (ui and String(ui.get("open_panel")) != ""):
		close_wheel(false)
		return
	var v := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if v.length() > 0.0:
		wheel.feed_pad(v)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and wheel != null:
		close_wheel(false)
