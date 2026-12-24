extends Node
## Rough-and-tumble network node (one per world, fixed name "CombatNet", built by CombatExt.build).
## A player asks the host to punch; the HOST checks cooldown, reach and facing and picks who is hit;
## the hit player's own PC then starts the normal ragdoll (Player.start_ragdoll_local), so the
## existing knock-over + get-up is reused. Nobody is hurt and nothing is lost.

const ACTION := "combat_punch"
const GEAR_ACTION := "combat_gear"   # Y: switch to the next piece of ranch gear (and back to bare fists)

var _next_local := 0.0          # my own cooldown (seconds, local clock)
var _last_punch: Dictionary = {}  # host: peer -> time of the last accepted punch
var _immune: Dictionary = {}      # host: peer -> time until which this player cannot be knocked again
var _req_rate: Dictionary = {}    # host: peer -> [window start ms, count]


func _ready() -> void:
	if not InputMap.has_action(ACTION):
		InputMap.add_action(ACTION, 0.2)
		var k := InputEventKey.new()
		k.physical_keycode = KEY_R
		InputMap.action_add_event(ACTION, k)
		var jb := InputEventJoypadButton.new()
		jb.button_index = JOY_BUTTON_B
		InputMap.action_add_event(ACTION, jb)
	if not InputMap.has_action(GEAR_ACTION):
		InputMap.add_action(GEAR_ACTION, 0.2)
		var ky := InputEventKey.new()
		ky.physical_keycode = KEY_Y
		InputMap.action_add_event(GEAR_ACTION, ky)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


var _gear_t := 0.0
var _shown: Dictionary = {}   # player instance id -> [gear id, model node]


func _process(delta: float) -> void:
	_gear_t -= delta
	if _gear_t <= 0.0:
		_gear_t = 0.2
		_sync_gear_models()
	# A friend who is knocked over: keep their body node with the tumbling ragdoll, exactly as their
	# own PC does for itself. Without this the legs stretch back to the spot where they stood.
	for n in get_tree().get_nodes_in_group("players"):
		var o := n as Player
		if o and not o.is_local and o.state == "ragdoll" and o.rig and o.rig.ragdolling:
			o.global_position = o.rig.ragdoll_center() - Vector3(0, 0.5, 0)


func _local() -> Player:
	return get_tree().get_first_node_in_group("local_player") as Player


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(ACTION):
		var p := _local()
		if p and not p.is_bot and not p.ui_blocked():
			if GunNet.in_hand(p):
				GunNet.inst.try_reload()   # with a gun out, R reloads it
			else:
				try_punch()
	elif event.is_action_pressed(GEAR_ACTION):
		var p := _local()
		if p and not p.is_bot and not p.ui_blocked():
			next_gear()


## Y: hold the next piece the ranch owns (after the last one: bare fists).
func next_gear() -> void:
	var cur := CombatGear.index_of(CombatExt.held_by(Net.my_id()))
	for k in range(1, CombatGear.count() + 2):
		var i := (cur + k) % (CombatGear.count() + 1)
		if i == 0 or CombatGear.owned(CombatGear.id_at(i)):
			Game.request("combat_hold", [i])
			Events.toast.emit("Holding: %s" % CombatGear.label(CombatGear.id_at(i)) if i > 0 else "Bare fists")
			return


## Show every player's held gear in their hand (from the host's synced list); hidden while a farm
## tool, food or a crate is in the hand, or while driving.
func _sync_gear_models() -> void:
	var alive := {}
	for n in get_tree().get_nodes_in_group("players"):
		var o := n as Player
		if o == null or o.rig == null:
			continue
		var key := o.get_instance_id()
		alive[key] = true
		var want := CombatExt.held_by(o.peer_id)
		var cur: Array = _shown.get(key, ["", null])
		if String(cur[0]) != want or (want != "" and not is_instance_valid(cur[1])):
			if is_instance_valid(cur[1]):
				(cur[1] as Node).queue_free()
			var gn := GunNet.inst
			if gn and GunDefs.is_gun(String(cur[0])):
				gn.detach(o)
			cur = [want, null]
			if want != "" and GunDefs.is_gun(want):
				if gn:
					cur[1] = gn.attach(o, want)   # guns: GunNet seats them and poses both hands
			elif want != "":
				var m := CombatGear.model(want)
				if m and CombatGear.seat(o.rig, m, want):
					cur[1] = m
				elif m:
					m.free()
			elif o.rig.human and not (o._hand_item and is_instance_valid(o._hand_item)):
				o.rig.human.set_grip(1, 0.0)
			_shown[key] = cur
		var m2: Node3D = cur[1] as Node3D if is_instance_valid(cur[1]) else null
		if m2:
			var busy: bool = (o._hand_item != null and is_instance_valid(o._hand_item)) or o.carrying != "" or o.seat_vehicle != null
			if m2.visible == busy:
				m2.visible = not busy
				if not busy and o.rig.human and not o.rig.human.is_animal:
					o.rig.human.set_grip(1, 1.0, m2.transform)
				if GunNet.inst and GunDefs.is_gun(String(cur[0])):
					GunNet.inst.set_active(o, not busy)
	for k in _shown.keys():
		if not alive.has(k):
			_shown.erase(k)


## The local player throws a punch (key R). Returns true when the swing started.
func try_punch() -> bool:
	var p := _local()
	if p == null or p.state != "walk" or p.seat_vehicle or p.carrying != "":
		return false
	if SocialBox.boxing(p):   # --- social seat --- in the ring R does nothing (the gloves have their own keys)
		return false
	if p.build and p.build.active:
		return false
	if GunDefs.is_gun(CombatExt.held_by(Net.my_id())):
		return false   # guns are fired with the mouse (GunNet)
	var now := _now()
	if now < _next_local:
		return false
	var gear := CombatExt.held_by(Net.my_id())
	_next_local = now + float(CombatGear.stats(gear).cd)
	var yaw: float = p._yaw
	p._facing = yaw                      # turn the body to where the camera looks, like a snowball throw
	if String(CombatGear.stats(gear).kind) == "melee":
		p.velocity += CombatExt.forward(yaw) * 3.5   # the little step into the punch
	_show_swing(p)
	if multiplayer.is_server():
		_host_punch(Net.my_id(), yaw)
	else:
		req_punch.rpc_id(1, yaw)
	return true


## Player -> host: "I punch, facing yaw".
@rpc("any_peer", "call_remote", "reliable")
func req_punch(yaw: Variant) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not Net.players.has(sender):
		return
	if typeof(yaw) != TYPE_FLOAT or not is_finite(yaw):
		return
	var ms := Time.get_ticks_msec()
	var r: Array = _req_rate.get(sender, [ms, 0])
	if ms - int(r[0]) > 1000:
		r = [ms, 0]
	r[1] = int(r[1]) + 1
	_req_rate[sender] = r
	if int(r[1]) > 6:
		return
	_host_punch(sender, wrapf(yaw, -PI, PI))


func _host_punch(att_id: int, yaw: float) -> void:
	var now := _now()
	var gear := CombatExt.held_by(att_id)
	if not CombatGear.cooldown_ok(gear, now, float(_last_punch.get(att_id, -100.0))):
		return
	var att := Game._player_node(att_id) as Player
	if att == null or att.state != "walk" or att.seat_vehicle:
		return
	_last_punch[att_id] = now
	for id in Net.targets():
		if id != att_id:
			fx_swing.rpc_id(id, att_id)
	if att_id != Net.my_id():
		_show_swing(att)
	if HuntExt.ON and String(CombatGear.stats(gear).kind) == "horn":   # --- hunt seat --- wolves and wild dogs run from the horn
		HuntExt.host_horn(att.global_position)
	var bear := get_parent().get_node_or_null("CombatBear")
	if bear and bear.host_punched(att, yaw, gear):
		return
	if not CombatExt.pvp:
		return
	var victim := _pick_victim(att, yaw, now, gear)
	if victim == null:
		return
	if CombatGear.blocks(CombatExt.held_by(victim.peer_id), _yaw_of(victim), victim.global_position, att.global_position):
		for id in Net.targets():
			fx_block.rpc_id(id, victim.peer_id)
		fx_block(victim.peer_id)
		return
	_immune[victim.peer_id] = now + CombatExt.IMMUNE
	var push := CombatGear.push_with(gear, yaw)
	if victim.peer_id == Net.my_id():
		_knocked(att_id, push, "")
	else:
		knock.rpc_id(victim.peer_id, att_id, push, "")   # --- hunt seat --- (no animal word)
	for id in Net.targets():
		fx_hit.rpc_id(id, att_id, victim.peer_id)
	_show_hit(att_id, victim.peer_id)


## Host: something that is not a player (the bear) knocks a player over. True when the player fell.
## --- hunt seat --- `word`: what the knocked-over player reads ("A wolf knocked you over!"); "" = the bear.
func host_swat(victim: Player, push: Vector3, from_pos: Vector3 = Vector3.INF, word: String = "") -> bool:
	if not multiplayer.is_server() or victim == null:
		return false
	var now := _now()
	if victim.state != "walk" or victim.seat_vehicle != null or now < float(_immune.get(victim.peer_id, 0.0)):
		return false
	if from_pos.is_finite() and CombatGear.blocks(CombatExt.held_by(victim.peer_id), _yaw_of(victim), victim.global_position, from_pos):
		_immune[victim.peer_id] = now + 1.0
		for id in Net.targets():
			fx_block.rpc_id(id, victim.peer_id)
		fx_block(victim.peer_id)
		return false
	_immune[victim.peer_id] = now + CombatExt.IMMUNE
	if victim.peer_id == Net.my_id():
		_knocked(0, push, word)   # --- hunt seat --- the animal's own word
	else:
		knock.rpc_id(victim.peer_id, 0, push, word)
	for id in Net.targets():
		fx_hit.rpc_id(id, 0, victim.peer_id)
	_show_hit(0, victim.peer_id)
	return true


## Host: a checked gun shot knocks a friend over (GunNet decided it hit; knock-overs are on). The same
## tumble, five seconds of "just got up" and the same stars as a punch, with a bigger word.
func host_shot_knock(att_id: int, victim: Player, push: Vector3) -> bool:
	if not multiplayer.is_server() or victim == null:
		return false
	var now := _now()
	if victim.state != "walk" or victim.seat_vehicle != null or now < float(_immune.get(victim.peer_id, 0.0)):
		return false
	if CombatGear.blocks(CombatExt.held_by(victim.peer_id), _yaw_of(victim), victim.global_position, victim.global_position - push.normalized() * 3.0):
		for id in Net.targets():
			fx_block.rpc_id(id, victim.peer_id)
		fx_block(victim.peer_id)
		return false
	_immune[victim.peer_id] = now + CombatExt.IMMUNE
	if victim.peer_id == Net.my_id():
		_knocked(att_id, push, "")
	else:
		knock.rpc_id(victim.peer_id, att_id, push, "")   # --- hunt seat --- (no animal word)
	for id in Net.targets():
		fx_hit.rpc_id(id, att_id, victim.peer_id)
	_show_hit(att_id, victim.peer_id)
	print("[combat] %d shot %d over" % [att_id, victim.peer_id])
	return true


func _yaw_of(o: Player) -> float:
	return o._facing if o.is_local else o.rotation.y


## Host -> everyone: the pot lid blocked a hit.
@rpc("authority", "call_remote", "reliable")
func fx_block(victim_id: int) -> void:
	var vic := Game._player_node(victim_id) as Player
	if vic == null:
		return
	var at := vic.global_position + Vector3(0, 1.3, 0)
	Burst.spawn(get_parent(), at, Color("#d6dde0"), 12, 4.0, 0.12, 0.45, -6.0, 1.5)
	SoundDirector.at("mug_clink", at, 2.0, 0.6)
	_bonk_label(get_parent(), at + Vector3(0, 1.0, 0), "BLOCK!")


func _pick_victim(att: Player, yaw: float, now: float, gear: String = "") -> Player:
	var best: Player = null
	var best_d := 999.0
	for n in get_tree().get_nodes_in_group("players"):
		var o := n as Player
		if o == null or o == att or not Net.players.has(o.peer_id):
			continue
		var down := o.state != "walk" or o.seat_vehicle != null or now < float(_immune.get(o.peer_id, 0.0))
		if not CombatGear.can_hit_with(gear, att.global_position, yaw, o.global_position, down):
			continue
		var d := att.global_position.distance_to(o.global_position)
		if d < best_d:
			best = o
			best_d = d
	return best


## Host -> the player who was hit: fall over (your own PC runs your ragdoll and shows it to everyone).
@rpc("authority", "call_remote", "reliable")
func knock(att_id: int, push: Vector3, word: String) -> void:   # --- hunt seat --- + word
	_knocked(att_id, push, word)


func _knocked(att_id: int, push: Vector3, word: String = "") -> void:
	if not push.is_finite():
		return
	var p := _local()
	if p == null or p.state != "walk" or p.seat_vehicle:
		return
	push = push.limit_length(8.0)
	p.start_ragdoll_local(push, push * 6.0)
	if p.state == "ragdoll":
		print("[combat] knocked over by ", att_id)
		var how := "shot you over (just a tumble)" if GunDefs.is_gun(CombatExt.held_by(att_id)) else "bopped you over"
		# --- hunt seat --- an animal names itself (wolf, wild dog, boar); "" stays the bear
		var beast := word.substr(0, 60) if word != "" else "The bear swatted you over!"
		Events.toast.emit(beast if att_id == 0 else "%s %s!" % [Net.player_name(att_id), how])


## Host -> everyone else: show the arm swing of this player.
@rpc("authority", "call_remote", "unreliable")
func fx_swing(att_id: int) -> void:
	var att := Game._player_node(att_id) as Player
	if att and not att.is_local:
		_show_swing(att)


## Host -> everyone: stars, "BONK!" and a thump where the punch landed.
@rpc("authority", "call_remote", "reliable")
func fx_hit(att_id: int, victim_id: int) -> void:
	_show_hit(att_id, victim_id)


func _show_swing(p: Player) -> void:
	if p.rig == null:
		return
	var gear := CombatExt.held_by(p.peer_id)
	var s := CombatGear.stats(gear)
	p.rig.play_emote(CombatGear.motion(gear))   # shove = jab, chop = overhead swing, throw = shot, cheer = horn up
	var at := p.global_position + Vector3(0, 1.2, 0)
	var fwd := CombatExt.forward(_yaw_of(p))
	match String(s.kind):
		"shot":
			SoundDirector.at("throw", at, -1.0, 1.6)
			_pellet(at + fwd * 0.5 + Vector3(0, 0.2, 0), fwd, float(s.reach), gear == "w_blaster")
			return
		"horn":
			SoundDirector.at("alarm", at, -3.0, 1.5)
			SoundDirector.at("race_beep", at, 2.0, 0.55)
			_ring(at + fwd * 1.0)
			return
	if gear != "":
		SoundDirector.at("throw", at, -2.0, 0.9)
		return
	# (bare fists: the old jab sound below)   # the chars seat's punch motion (a nicer jab can come through the same call)
	SoundDirector.at("throw", p.global_position + Vector3(0, 1.2, 0), -2.0, 1.35)


## A little pellet / snowball flying out (looks only: the host already decided the hit).
func _pellet(from: Vector3, dir: Vector3, reach: float, snow: bool) -> void:
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.11 if snow else 0.05
	sm.height = sm.radius * 2.0
	sm.radial_segments = 10
	sm.rings = 6
	m.mesh = sm
	m.material_override = Toon.mat(Color("#f7f7f7") if snow else Color("#6d5a4b"), 0.0)
	get_parent().add_child(m)
	m.global_position = from
	var tw := m.create_tween()
	tw.tween_property(m, "global_position", from + dir * reach + Vector3(0, -0.4, 0), reach / 26.0)
	tw.tween_callback(func() -> void:
		if snow:
			Burst.spawn(get_parent(), m.global_position, Color("#ffffff"), 8, 2.5, 0.1, 0.4, -6.0, 1.0)
		m.queue_free())


## The air horn: a pale ring that grows and fades.
func _ring(at: Vector3) -> void:
	var m := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.5
	tm.rings = 24
	tm.ring_segments = 6
	m.mesh = tm
	m.material_override = Toon.mat(Color("#f3e3bf"), 0.0)
	get_parent().add_child(m)
	m.global_position = at
	m.rotation.x = PI * 0.5
	var tw := m.create_tween()
	tw.tween_property(m, "scale", Vector3.ONE * 6.0, 0.6).set_ease(Tween.EASE_OUT)
	tw.tween_callback(m.queue_free)


func _show_hit(att_id: int, victim_id: int) -> void:
	var vic := Game._player_node(victim_id) as Player
	if vic == null:
		return
	var att := Game._player_node(att_id) as Player
	var at := vic.global_position + Vector3(0, 1.25, 0)
	if att:
		at = at.lerp(att.global_position + Vector3(0, 1.25, 0), 0.3)
	var w := get_parent()
	Burst.spawn(w, at, Color("#ffd23f"), 16, 5.0, 0.16, 0.55, -7.0, 2.0)
	Burst.spawn(w, at, Color("#ffffff"), 10, 3.5, 0.2, 0.7, -3.0, 0.6)
	var gear := CombatExt.held_by(att_id) if att_id != 0 else ""
	if GunDefs.is_gun(gear):
		at = vic.global_position + Vector3(0, 1.25, 0)
	match gear:
		"w_pan":
			SoundDirector.at("mug_clink", at, 4.0, 0.45)
			SoundDirector.at("punch_big", at, -2.0, 1.0)
		"w_bat":
			SoundDirector.at("punch_big", at, 0.0, 0.9)
		"w_noodle":
			SoundDirector.at("pop", at, 0.0, 0.7)
		"w_blaster", "w_sling":
			SoundDirector.at("splat", at, 0.0, 1.0)
		"g_spud":
			SoundDirector.at("punch_big", at, 0.0, 0.8)
		"g_pistol", "g_revolver", "g_lever", "g_double", "g_pump", "g_scoped", "g_flare", "g_rocket":
			SoundDirector.at("punch", at, 0.0, 0.9)
		_:
			SoundDirector.at("punch", at, 0.0, 1.0)
	var word := "CLANG!" if gear == "w_pan" else ""
	if GunDefs.is_gun(gear):
		word = ["POW!", "BLAM!", "WHAM!", "KAPOW!"][_word_i % 4] if gear != "g_spud" else "SPUD!"
	_bonk_label(w, at + Vector3(0, 1.25, 0), word)
	if vic.rig:
		vic.rig.set_expression("open", 1.6)
		vic.rig.dizzy(2.0)
	if att and att.rig:
		att.rig.set_expression("grin", 1.2)
	if att and att.is_local:
		att.shake(0.08)


const WORDS: Array[String] = ["BONK!", "BOP!", "POW!", "THWAP!"]
var _word_i := 0


func _bonk_label(w: Node, at: Vector3, word: String = "") -> void:
	var l := Label3D.new()
	l.text = word if word != "" else WORDS[_word_i % WORDS.size()]
	_word_i += 1
	l.font = load("res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf")
	l.font_size = 96
	l.pixel_size = 0.0036
	l.outline_size = 26
	l.modulate = Color("#ffd23f")
	l.outline_modulate = Color("#3a2414")
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	w.add_child(l)
	l.global_position = at
	l.scale = Vector3.ONE * 0.3
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector3.ONE * 1.15, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "position:y", l.position.y + 0.5, 0.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.3)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.3)
	tw.tween_callback(l.queue_free)


# ======================================================================== test + pictures
## `--shot ext_combat_duel` on a host AND on a joined friend: the friend punches the host over,
## the host gets up and punches the friend over. Prints "[combat] DUEL ... PASS" lines.
func duel(main: Node, p: Player) -> void:
	var tree := get_tree()
	var other: Player = null
	var t0 := _now()
	while other == null and _now() - t0 < 150.0:
		for n in tree.get_nodes_in_group("players"):
			if n != p and (n as Player) != null and Net.players.has((n as Player).peer_id):
				other = n
		await tree.create_timer(0.25).timeout
	if other == null:
		print("[combat] DUEL FAIL: no friend showed up")
		tree.quit()
		return
	var who := "host" if multiplayer.is_server() else "friend"
	await tree.create_timer(2.0).timeout
	if multiplayer.is_server():
		# 1) wait to be punched over by the friend and to stand up again
		if not await _wait_state(p, "ragdoll", 60.0):
			print("[combat] DUEL FAIL: host was never knocked over")
		else:
			print("[combat] DUEL host knocked over OK")
		if not await _wait_state(p, "walk", 12.0):
			print("[combat] DUEL FAIL: host did not get up")
		else:
			print("[combat] DUEL host got up OK")
		await tree.create_timer(1.0).timeout
	else:
		# 0) a punch from too far away must do nothing
		_stand_by(p, other, 6.0)
		await tree.create_timer(0.8).timeout
		try_punch()
		await tree.create_timer(1.2).timeout
		print("[combat] DUEL far punch ", "ignored OK" if other.state == "walk" else "FAIL: it knocked the host over")
	# both: step up to the other player and punch
	var cam: Camera3D = null
	if DisplayServer.get_name() != "headless":
		cam = Camera3D.new()
		cam.fov = 50
		get_parent().add_child(cam)
		main._attach_fx(cam)
		cam.current = true
		Game.minutes = 11.5 * 60.0
	_stand_by(p, other, 1.25)
	if cam:
		var mid := (p.global_position + other.global_position) * 0.5
		var side := CombatExt.forward(p._yaw).cross(Vector3.UP)
		cam.global_position = mid + side * 5.2 + Vector3(0, 1.5, 0) + CombatExt.forward(p._yaw) * 0.4
		cam.look_at(mid + Vector3(0, 0.9, 0) + CombatExt.forward(p._yaw) * 1.3)
	await tree.create_timer(0.9).timeout
	var ok := try_punch() and await _wait_state(other, "ragdoll", 4.0)
	if cam:
		await tree.create_timer(0.1).timeout
		main._save_shot("1_swing")
		await tree.create_timer(0.25).timeout
		main._save_shot("2_knocked")
		await tree.create_timer(0.9).timeout
		main._save_shot("3_down")
	if ok:
		print("[combat] DUEL %s punch knocked the other over OK" % who)
		# a second punch on someone who is down must not count
		await tree.create_timer(CombatExt.COOLDOWN + 0.1).timeout
		try_punch()
		if await _wait_state(other, "walk", 25.0):
			print("[combat] DUEL %s saw the other get up OK" % who)
			print("[combat] DUEL %s PASS" % who.to_upper())
		else:
			print("[combat] DUEL FAIL: the other never got up")
	else:
		print("[combat] DUEL FAIL: %s punch did not knock the other over" % who)
	if cam:
		main._save_shot("4_up_again")
	if not multiplayer.is_server():
		# 2) now the host's turn: wait to be knocked over and to get up
		if await _wait_state(p, "ragdoll", 30.0) and await _wait_state(p, "walk", 12.0):
			print("[combat] DUEL friend was knocked over by the host and got up OK")
		else:
			print("[combat] DUEL FAIL: friend was not knocked over by the host")
	await tree.create_timer(3.0).timeout
	tree.quit()


## `--shot ext_combat_gear` on a host AND a joined friend: the host buys the Wooden Bat at
## Bonk & Bramble, the friend joins late and must see it in the host's hand, the friend buys the
## Frying Pan, both see each other's gear, then the knock-over duel runs with the gear in hand.
func gear_test(main: Node, p: Player) -> void:
	var tree := get_tree()
	var who := "host" if multiplayer.is_server() else "friend"
	var shop: Node3D = get_parent().get_node_or_null("CombatShop")
	if shop == null:
		print("[combat] GEAR FAIL: no shop")
		tree.quit()
		return
	var cam: Camera3D = null
	if DisplayServer.get_name() != "headless":
		cam = Camera3D.new()
		cam.fov = 55
		get_parent().add_child(cam)
		main._attach_fx(cam)
		cam.current = true
		Game.minutes = 11.0 * 60.0
	var front := shop.to_global(Vector3(0, 0.3, CombatShop.D * 0.5 + 2.5))
	p.global_position = front
	p.velocity = Vector3.ZERO
	await tree.create_timer(1.0).timeout
	if cam:
		cam.global_position = shop.to_global(Vector3(5.5, 2.4, CombatShop.D * 0.5 + 11.0))
		cam.look_at(shop.to_global(Vector3(0, 2.0, 0)))
		await tree.create_timer(0.6).timeout
		main._save_shot("shop_1_outside")
		p.global_position = shop.to_global(Vector3(1.0, 0.3, 1.2))
		cam.global_position = shop.to_global(Vector3(2.6, 1.9, CombatShop.D * 0.5 - 0.4))
		cam.look_at(shop.to_global(Vector3(-1.2, 1.2, -1.6)))
		await tree.create_timer(0.6).timeout
		main._save_shot("shop_2_inside")
		var wx := -CombatShop.W * 0.5
		cam.fov = 50
		cam.global_position = shop.to_global(Vector3(wx + 3.6, 1.45, 0.1))
		cam.look_at(shop.to_global(Vector3(wx, 1.35, 0.1)))
		await tree.create_timer(0.6).timeout
		main._save_shot("weapon_lineup")
		p.global_position = shop.to_global(Vector3(-1.4, 0.45, CombatShop.D * 0.5 + 1.2))
		Game.minutes = 21.0 * 60.0
		cam.fov = 55
		cam.global_position = shop.to_global(Vector3(7.0, 2.2, CombatShop.D * 0.5 + 12.0))
		cam.look_at(shop.to_global(Vector3(0, 2.0, 0)))
		await tree.create_timer(1.2).timeout
		main._save_shot("shop_3_night")
		Game.minutes = 11.0 * 60.0
		cam.global_position = shop.to_global(Vector3(-9.0, 2.0, CombatShop.D * 0.5 + 9.0))
		cam.look_at(shop.to_global(Vector3(0, 1.8, 0)))
		await tree.create_timer(1.2).timeout
		main._save_shot("shop_4_threequarter")
		p.global_position = front
	var mine := "w_bat" if multiplayer.is_server() else "w_pan"
	var other: Player = null
	if not multiplayer.is_server():
		for i in 1500:
			other = _first_other(p)
			if other:
				break
			await tree.create_timer(0.1).timeout
		await tree.create_timer(1.0).timeout
		var shown: Array = _shown.get(other.get_instance_id(), ["", null]) if other else ["", null]
		var ok_late := other != null and CombatExt.held_by(other.peer_id) == "w_bat" and is_instance_valid(shown[1])
		print("[combat] GEAR friend joined late and sees the host holding the bat %s" % ("OK" if ok_late else "FAIL"))
	var w0: int = Game.wallet
	Game.request("combat_buy", [CombatGear.index_of(mine)])
	var bought := false
	for i in 60:
		if CombatGear.owned(mine) and CombatExt.held_by(Net.my_id()) == mine:
			bought = true
			break
		await tree.create_timer(0.1).timeout
	var paid: bool = Game.wallet <= w0 - int(CombatGear.stats(mine).price) + 1
	print("[combat] GEAR %s bought the %s %s (wallet %d -> %d)" % [who, CombatGear.label(mine), "OK" if bought and paid else "FAIL", w0, Game.wallet])
	await tree.create_timer(0.6).timeout
	var mine_shown: Array = _shown.get(p.get_instance_id(), ["", null])
	print("[combat] GEAR %s holds it in the hand %s" % [who, "OK" if is_instance_valid(mine_shown[1]) and (mine_shown[1] as Node3D).is_visible_in_tree() else "FAIL"])
	if not multiplayer.is_server():
		# swap: back to bare fists, then take it again (the host decides both)
		Game.request("combat_hold", [0])
		var empty := false
		for i in 50:
			if CombatExt.held_by(Net.my_id()) == "":
				empty = true
				break
			await tree.create_timer(0.1).timeout
		await tree.create_timer(0.5).timeout
		var gone: bool = not is_instance_valid((_shown.get(p.get_instance_id(), ["", null]) as Array)[1])
		print("[combat] GEAR friend put it back (bare fists) %s" % ("OK" if empty and gone else "FAIL"))
		Game.request("combat_hold", [CombatGear.index_of(mine)])
		var again := false
		for i in 50:
			if CombatExt.held_by(Net.my_id()) == mine:
				again = true
				break
			await tree.create_timer(0.1).timeout
		await tree.create_timer(0.5).timeout
		var back: bool = is_instance_valid((_shown.get(p.get_instance_id(), ["", null]) as Array)[1])
		print("[combat] GEAR friend took it again %s" % ("OK" if again and back else "FAIL"))
	if cam:
		cam.fov = 40
		var f := CombatExt.forward(p._facing)
		cam.global_position = p.global_position + f * 2.2 + f.cross(Vector3.UP) * 0.9 + Vector3(0, 1.4, 0)
		cam.look_at(p.global_position + Vector3(0, 1.0, 0))
		await tree.create_timer(0.4).timeout
		main._save_shot("gear_in_hand")
		var pn := CombatPanel.open(tree, mine)
		await tree.create_timer(0.6).timeout
		main._save_shot("panel_weapons")
		pn.close()
		cam.queue_free()
	if multiplayer.is_server():
		for i in 3000:
			other = _first_other(p)
			if other and CombatExt.held_by(other.peer_id) == "w_pan":
				break
			await tree.create_timer(0.1).timeout
		var shown2: Array = ["", null]
		for i in 100:   # the friend also puts it back and takes it again: wait until it is in the hand
			await tree.create_timer(0.1).timeout
			shown2 = _shown.get(other.get_instance_id(), ["", null]) if other else ["", null]
			if is_instance_valid(shown2[1]) and String(shown2[0]) == "w_pan":
				break
		print("[combat] GEAR host sees the friend holding the pan %s" % ("OK" if other and is_instance_valid(shown2[1]) else "FAIL"))
	await duel(main, p)


func _first_other(p: Player) -> Player:
	for n in get_tree().get_nodes_in_group("players"):
		var o := n as Player
		if o and o != p and Net.players.has(o.peer_id):
			return o
	return null


func _wait_state(pl: Player, st: String, secs: float) -> bool:
	var t0 := _now()
	while is_instance_valid(pl) and pl.state != st and _now() - t0 < secs:
		await get_tree().create_timer(0.1).timeout
	return is_instance_valid(pl) and pl.state == st


## Put my player `dist` metres from the other one, facing them.
func _stand_by(p: Player, other: Player, dist: float) -> void:
	var o := other.global_position
	var from := o + Vector3(dist, 0.1, 0.0)
	p.global_position = from
	p.velocity = Vector3.ZERO
	var to := o - from
	var yaw := atan2(-to.x, -to.z)
	p._yaw = yaw
	p._facing = yaw
