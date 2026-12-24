class_name FarmCtl
extends Node3D
## Farm seat: the one node (a child of the World) that runs the hands-on minigames.
## - At a cow with milk or at a prepared field plot it takes over the E key of the player on this PC:
##   a tap starts the work by hand, holding E does it the old quick way. Bots and the flow test never
##   come through here (they call the interact directly), so the quick way stays what it was.
## - It asks the host for the claim, starts the session when the claim arrives, holds the player on the
##   stool / kneeler, and gives camera, body and keys back when the session ends for ANY reason:
##   Esc, walking away, the claim taken back by the host, a new day (sleep / night skip), the host
##   leaving, the world being closed.
## - On the host it keeps a claimed cow standing still and tidies forgotten claims.
## - For everyone it draws the stool and the bucket beside a cow that a friend is milking.

const TAP_SEC := 0.4          # E held longer than this = the quick way
const WAIT_SEC := 2.5         # how long we wait for the host to answer
const A_LEFT := "farm_left"
const A_RIGHT := "farm_right"

var session: FarmSession = null
var _hold_t := -1.0
var _hold: Dictionary = {}
var _pend: Dictionary = {}
var _pend_t := 0.0
var _saved_mask := 1
var _saved_rig := true
var _grace := 0.0
var _lost_t := 0.0
var _tidy_t := 0.0
var _prop_t := 0.0
var _props: Dictionary = {}       # "m12" / "p3" -> {"n": Node3D, "peer": int}
var _hint_layer: CanvasLayer = null
var _hint: Label = null
var _ending := false


func _ready() -> void:
	process_priority = 10
	process_physics_priority = 20
	_actions()
	Game.ext_changed.connect(_on_ext)
	Game.day_started.connect(_on_day)
	Net.server_closed.connect(_on_closed)
	Net.peer_left.connect(_on_peer_left)
	_hint_layer = CanvasLayer.new()
	_hint_layer.layer = 4
	add_child(_hint_layer)
	_hint = Label.new()
	_hint.anchor_left = 0.0
	_hint.anchor_right = 1.0
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_top = -176.0
	_hint.offset_bottom = -152.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 15)
	_hint.add_theme_color_override("font_color", FarmSession.PAPER)
	_hint.add_theme_color_override("font_outline_color", FarmSession.INK)
	_hint.add_theme_constant_override("outline_size", 5)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.visible = false
	_hint_layer.add_child(_hint)


## Our two hand buttons. Left: left mouse button, Q, left trigger. Right: right mouse button, E, right trigger.
func _actions() -> void:
	for side in 2:
		var a := A_LEFT if side == 0 else A_RIGHT
		if InputMap.has_action(a):
			continue
		InputMap.add_action(a, 0.4)
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT if side == 0 else MOUSE_BUTTON_RIGHT
		InputMap.action_add_event(a, mb)
		var k := InputEventKey.new()
		k.physical_keycode = KEY_Q if side == 0 else KEY_E
		InputMap.action_add_event(a, k)
		var j := InputEventJoypadMotion.new()
		j.axis = JOY_AXIS_TRIGGER_LEFT if side == 0 else JOY_AXIS_TRIGGER_RIGHT
		j.axis_value = 1.0
		InputMap.action_add_event(a, j)


func _local() -> Player:
	return get_tree().get_first_node_in_group("local_player") as Player


func _me() -> int:
	return Net.my_id()


func cow_node(id: int) -> Animal:
	var nodes: Variant = get_parent().get("animal_nodes")
	if typeof(nodes) == TYPE_DICTIONARY and (nodes as Dictionary).has(id):
		var a: Variant = (nodes as Dictionary)[id]
		if is_instance_valid(a):
			return a as Animal
	return null


func plot_node(i: int) -> Node3D:
	var nodes: Variant = get_parent().get("plot_nodes")
	if typeof(nodes) == TYPE_ARRAY and i >= 0 and i < (nodes as Array).size():
		return (nodes as Array)[i] as Node3D
	return null


func player_of(peer: int) -> Player:
	for n in get_tree().get_nodes_in_group("players"):
		var p := n as Player
		if p != null and p.peer_id == peer:
			return p
	return null


## What we offer by hand at the thing the player is looking at: {} or {kind, id, busy}.
func offer(p: Player) -> Dictionary:
	if p == null or not is_instance_valid(p) or p.is_bot or Settings.cl_flow or Settings.cl_bot:
		return {}
	if p.state != "walk" or p.seat_vehicle != null or p.carrying != "" or p.ui_blocked():
		return {}
	if p.build != null and p.build.active:
		return {}
	var t: Node = p.interact_target
	if t == null or not is_instance_valid(t):
		return {}
	var a := t as Animal
	if a != null:
		if FarmExt.MILKABLE.has(a.type) and a._ready_now and not a._baby and a._fed():
			return {"kind": "milk", "id": a.animal_id, "busy": int(FarmExt.milk.get(a.animal_id, 0)), "t": t}
		return {}
	if FarmExt.PLANT_ON and t is Interactable and t.get_parent() != null and String(t.get_parent().name).begins_with("Plot"):
		var i := String(t.get_parent().name).substr(4).to_int()
		if plot_node(i) == t.get_parent() and FarmExt.plot_ok(i) and not FarmExt.seeds_in_store().is_empty():
			return {"kind": "plant", "id": i, "busy": int(FarmExt.plant.get(i, 0)), "t": t}
	return {}


# ------------------------------------------------------------------ keys
func _input(event: InputEvent) -> void:
	if session != null:
		_session_input(event)
		return
	if event.is_action_pressed("interact") and not event.is_echo():
		var o := offer(_local())
		if o.is_empty() or not _pend.is_empty():
			return
		get_viewport().set_input_as_handled()
		if int(o.busy) != 0 and int(o.busy) != _me():
			Events.toast.emit("%s is %s." % [Net.player_name(int(o.busy)), "milking her" if o.kind == "milk" else "planting here"])
			return
		_hold = o
		_hold_t = 0.0
	elif event.is_action_released("interact") and _hold_t >= 0.0:
		# a tap: do it by hand
		get_viewport().set_input_as_handled()
		var o := _hold
		_hold_t = -1.0
		_hold = {}
		start(String(o.kind), int(o.id))


func _session_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		session.aim((event as InputEventMouseMotion).relative)
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	for keep in ["voice_ptt", "player_list"]:
		if InputMap.has_action(keep) and event.is_action(keep):
			return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		end_session(true)
		return
	if not event.is_echo():
		for side in 2:
			var a := A_LEFT if side == 0 else A_RIGHT
			if event.is_action_pressed(a):
				session.hand(side, true)
			elif event.is_action_released(a):
				session.hand(side, false)
	if not (event is InputEventJoypadMotion):
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ start and end
## Ask the host for the cow / the plot. The session starts when the claim arrives.
func start(kind: String, id: int) -> void:
	if session != null or not _pend.is_empty():
		return
	_pend = {"kind": kind, "id": id}
	_pend_t = WAIT_SEC
	Game.request("farm_%s_start" % kind, [id])
	_check_pending()


func _mine(kind: String, id: int) -> bool:
	var d: Dictionary = FarmExt.milk if kind == "milk" else FarmExt.plant
	return int(d.get(id, 0)) == _me()


func _check_pending() -> void:
	if _pend.is_empty() or not _mine(String(_pend.kind), int(_pend.id)):
		return
	var kind := String(_pend.kind)
	var id := int(_pend.id)
	_pend = {}
	_begin(kind, id)


func _begin(kind: String, id: int) -> void:
	var p := _local()
	var s: FarmSession = null
	if p != null and p.state == "walk" and p.seat_vehicle == null:
		if kind == "milk":
			var cow := cow_node(id)
			if cow != null:
				var m := FarmMilk.new()
				m.cow = cow
				s = m
		else:
			var pn := plot_node(id)
			if pn != null:
				var f := FarmPlant.new()
				f.plot = pn
				s = f
	if s == null:
		Game.request("farm_stop", [])
		return
	s.ctl = self
	s.player = p
	s.kind = kind
	s.id = id
	s.auto = Settings.cl_shot != ""
	add_child(s)
	session = s
	s.begin()
	_saved_mask = p.collision_mask
	p.collision_mask = 0
	p.velocity = Vector3.ZERO
	p.state = "sit"
	_saved_rig = p.rig.visible
	p.rig.visible = false
	_grace = 0.6
	_lost_t = 0.0
	var yaw := s.seat_yaw()
	p.set("_yaw", yaw)
	_hold_player()
	_sync_props()


func _hold_player() -> void:
	var p := session.player
	p.velocity = Vector3.ZERO
	p.global_position = session.seat_pos()
	var yaw := session.seat_yaw()
	p.set("_facing", yaw)
	p.rotation.y = yaw


## Give everything back. tell_host: also hand the claim back (not needed when the result was sent).
func end_session(tell_host: bool) -> void:
	if session == null or _ending:
		return
	_ending = true
	var s := session
	session = null
	var p := s.player
	if tell_host and not s.sent_done and (multiplayer.is_server() or Net.is_online()):
		Game.request("farm_stop", [])
	s.close()
	if p != null and is_instance_valid(p):
		p.collision_mask = _saved_mask
		if is_instance_valid(p.rig):
			p.rig.visible = _saved_rig
		if p.state == "sit" and p.seat_vehicle == null:
			p.state = "walk"
	_ending = false
	_sync_props()


func _on_day(_d: int) -> void:
	end_session(true)


func _on_closed() -> void:
	_pend = {}
	end_session(false)


func _on_peer_left(_id: int) -> void:
	if multiplayer.is_server():
		FarmExt.tidy()


func _on_ext(seat: String) -> void:
	if seat != "farm":
		return
	_check_pending()
	_sync_props()


func _exit_tree() -> void:
	end_session(false)


# ------------------------------------------------------------------ every frame
func _physics_process(delta: float) -> void:
	if session == null:
		return
	var p := session.player
	if p == null or not is_instance_valid(p) or p.seat_vehicle != null:
		end_session(true)
		return
	_grace -= delta
	if p.state != "sit":
		if p.state == "walk" and _grace > 0.0:
			p.state = "sit"      # still holding a walk key from the way here
		else:
			end_session(true)
			return
	_hold_player()


func _process(delta: float) -> void:
	if multiplayer.is_server():
		_tidy_t -= delta
		if _tidy_t <= 0.0:
			_tidy_t = 0.5
			FarmExt.tidy()
		for id: int in FarmExt.milk:
			var c := cow_node(id)
			if c != null:
				c.idle_t = 1.0
				c._v = 0.0
				c._flee_t = 0.0
				c._scan_t = 1.0
				c._at_trough = false
				c.target = c.position
	_prop_t -= delta
	if _prop_t <= 0.0:
		_prop_t = 0.3
		_sync_props()
	if not _pend.is_empty():
		_pend_t -= delta
		_check_pending()
		if not _pend.is_empty() and _pend_t <= 0.0:
			_pend = {}
			if multiplayer.is_server() or Net.is_online():
				Game.request("farm_stop", [])
	if session != null:
		# right stick aims as well
		var st := Input.get_vector("look_left", "look_right", "look_up", "look_down") if InputMap.has_action("look_left") else Vector2.ZERO
		if st.length() > 0.15:
			session.aim(st * 620.0 * delta)
		if not session.finished and not _mine(session.kind, session.id):
			_lost_t += delta
			if _lost_t > 0.4:
				end_session(false)
		else:
			_lost_t = 0.0
		_hint.visible = false
		return
	var p := _local()
	var o := offer(p)
	if _hold_t >= 0.0:
		_hold_t += delta
		if o.is_empty() or o.kind != _hold.kind or o.id != _hold.id:
			_hold_t = -1.0
			_hold = {}
		elif _hold_t >= TAP_SEC:
			# held: the old quick way
			_hold_t = -1.0
			_hold = {}
			var t: Node = o.t
			if is_instance_valid(t) and t.has_method("interact"):
				t.call("interact", p)
	var text := ""
	if not o.is_empty() and _pend.is_empty():
		if int(o.busy) != 0 and int(o.busy) != _me():
			text = "%s is %s" % [Net.player_name(int(o.busy)), "milking her" if o.kind == "milk" else "planting here"]
		elif o.kind == "milk":
			text = "Tap E: milk her by hand   ·   Hold E: the quick way"
		else:
			text = "Tap E: plant by hand   ·   Hold E: the quick way"
	_hint.visible = text != ""
	if text != "" and _hint.text != text:
		_hint.text = text


# ------------------------------------------------------------------ what friends see
## A stool and a bucket beside every cow somebody is milking, a kneeling mat at every plot in work.
func _sync_props() -> void:
	var want := {}
	for id: int in FarmExt.milk:
		want["m%d" % id] = int(FarmExt.milk[id])
	for i: int in FarmExt.plant:
		want["p%d" % i] = int(FarmExt.plant[i])
	for k: String in _props.keys():
		if not want.has(k) or int(_props[k].peer) != int(want[k]) or not is_instance_valid(_props[k].n):
			if is_instance_valid(_props[k].n):
				(_props[k].n as Node).queue_free()
			_props.erase(k)
	for k: String in want:
		if _props.has(k):
			continue
		var peer := int(want[k])
		var id := k.substr(1).to_int()
		var local := session != null and peer == _me() and session.id == id
		var who := player_of(peer)
		var n: Node3D = null
		if k.begins_with("m"):
			var cow := cow_node(id)
			if cow == null:
				continue
			if local:
				n = FarmMilk.build_props(self, cow, (session as FarmMilk).sx, false)
			elif who != null and who.global_position.distance_to(cow.global_position) < 2.2 and who.state == "sit":
				n = FarmMilk.build_props(self, cow, FarmMilk.side_of(cow, who.global_position), true)
		else:
			var pn := plot_node(id)
			if pn == null:
				continue
			if local:
				n = FarmPlant.build_props(self, pn, (session as FarmPlant).edge)
			elif who != null and who.global_position.distance_to(pn.global_position) < 3.0 and who.state == "sit":
				n = FarmPlant.build_props(self, pn, FarmPlant.edge_of(pn, who.global_position))
		if n != null:
			_props[k] = {"n": n, "peer": peer}
