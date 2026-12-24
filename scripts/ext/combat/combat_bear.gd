extends Node3D
## The bear of Bear Woods (one per world, fixed name "CombatBear", built by CombatExt.build when BEARS is on).
## The host moves it and decides everything (who it charges, swats, its health, the reward);
## everyone else gets its place and mood about ten times a second. Health and "beaten today" live in
## CombatExt state, so late joiners and saves have them.
## Looks: the Blender-scripted bear (art_src/scripts/farm/build_bear.py: body, head, four legs), moved
## in code with eased motions: walk, charge, swipe (rears up and swats with a front paw), stagger when
## hit, backing off from the air horn, and when chased off it trots into the woods and falls asleep.

const DIR := "res://assets/models/animals/"
const S := 1.15         # model scale (authored at real size)
const SPEED := 5.0
const SIGHT := 20.0     # it notices a player this close
const LEASH := 34.0     # ... but only near its woods (distance from its den)
const SWAT_REACH := 3.3
const SWAT_GAP := 2.4
const SWIPE_TIME := 0.75
const PUNCH_REACH := 2.4   # added to a melee tool's reach: the bear is big
const SLEEP_SPOT := Vector3(-289.0, 0.0, -38.0)   # just inside the woods, where it naps when chased off (seen from the open snow)
const STATES := ["idle", "charge", "swipe", "scared", "flee", "away"]

var st := "idle"        # idle / charge / swipe / scared / flee / away (= asleep in the woods)
var _yaw := 0.0
var _to_pos := Vector3.ZERO
var _to_yaw := 0.0
var _send_t := 0.0
var _swat_t := 0.0
var _st_t := 0.0        # host: time left in swipe / scared / flee
var _flee_dir := Vector3(-1, 0, 0)
var _helpers: Dictionary = {}   # host: peer ids that landed a hit in this fight
var _swipe_target: Player = null
# looks
var _vis: Node3D
var _head: Node3D
var _legs: Array[Node3D] = []
var _leg_base: Array[Vector3] = []
var _head_base := Vector3.ZERO
var _phase := 0.0
var _last := Vector3.ZERO
var _spd := 0.0
var _clock := 0.0
var _swipe_k := 0.0     # 0..1 progress of the swat motion (every PC)
var _stagger := 0.0
var _hb: HumanBody = null   # --- art2 seat --- the remade bear: one skinned model that plays its own fight clips
var _sleep_k := 0.0     # 0 awake .. 1 lying down asleep
var _prev_st := "idle"
var _growl_t := 3.0
var _bar: Node3D
var _bar_fill: MeshInstance3D
var _zzz: Label3D
var _avoid := 0.0       # host: current steering offset (radians) around a tree
var _angry_at: Player = null   # host: the last player who shot it (guns seat)
var _angry_t := 0.0
const ANGRY_TIME := 9.0        # seconds it stays after a shooter
const ANGRY_LEASH := 75.0      # ... while they are this close to its den


func _ready() -> void:
	_build()
	global_position = _home()
	_to_pos = global_position
	_last = global_position


var _home_at := Vector3.INF
var _sleep_at := Vector3.INF
var _yaw_shown := INF


func _home() -> Vector3:
	if _home_at == Vector3.INF:   # the ground never changes: asked once (it was asked twice every tick)
		var h: Vector3 = CombatExt.BEAR_HOME
		_home_at = Vector3(h.x, MapBuilder.height(h.x, h.z), h.z)
	return _home_at


func _sleep_spot() -> Vector3:
	if _sleep_at == Vector3.INF:
		var ss := CombatExt.BEAR_HOME + (SLEEP_SPOT - Vector3(-282.0, 0.0, -10.0))   # --- rh2 seat --- SLEEP_SPOT today; beside the den on the new map
		_sleep_at = Vector3(ss.x, MapBuilder.height(ss.x, ss.z), ss.z)
	return _sleep_at


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


# ------------------------------------------------------------------------ looks
func _vec(a: Variant, fallback: Vector3) -> Vector3:
	if a is Array and (a as Array).size() == 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return fallback


func _build() -> void:
	_vis = Node3D.new()
	_vis.rotation.y = PI   # the model looks along +Z; the bear node looks along -Z
	add_child(_vis)
	var s := Animal.sockets("bear")
	var body := Props.load_model(DIR + "bear_body.glb", S, 0.0)
	if body:
		_vis.add_child(body)
	_head_base = _vec(s.get("head", []), Vector3(0, 1.12, 0.7)) * S
	_head = Node3D.new()
	_head.position = _head_base
	_vis.add_child(_head)
	var hm := Props.load_model(DIR + "bear_head.glb", S, 0.0)
	if hm:
		_head.add_child(hm)
	for lp: Variant in s.get("legs", [[-0.3, 0.46, 0.5], [0.3, 0.46, 0.5], [-0.3, 0.46, -0.62], [0.3, 0.46, -0.62]]):
		var leg := Node3D.new()
		leg.position = _vec(lp, Vector3.ZERO) * S
		_vis.add_child(leg)
		var lm := Props.load_model(DIR + "bear_leg.glb", S, 0.0)
		if lm:
			leg.add_child(lm)
		_legs.append(leg)
		_leg_base.append(leg.position)
	# slim health bar (shown while fighting) - faces the camera
	_bar = Node3D.new()
	_bar.position = Vector3(0, 2.25 * S, 0)
	add_child(_bar)
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.3, 0.11, 0.02)
	back.mesh = bm
	back.material_override = Toon.mat(Color("#3a2414"), 0.0, 0.3)
	_bar.add_child(back)
	_bar_fill = MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(1.22, 0.06, 0.02)
	_bar_fill.mesh = fm
	_bar_fill.material_override = Toon.mat(Color("#e0b341"), 0.0, 0.6)
	_bar_fill.position = Vector3(0, 0, 0.012)
	_bar.add_child(_bar_fill)
	_bar.visible = false
	_build_skinned()   # --- art2 seat ---
	_zzz = Label3D.new()
	_zzz.text = "z Z z"
	_zzz.font = load("res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf")
	_zzz.font_size = 72
	_zzz.pixel_size = 0.005
	_zzz.outline_size = 14
	_zzz.modulate = Color("#f3e3bf")
	_zzz.outline_modulate = Color("#3a2414")
	_zzz.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_zzz.position = Vector3(0, 1.6, -1.2)
	_zzz.visible = false
	add_child(_zzz)


# ------------------------------------------------------------------------ every frame
func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_host_tick(delta)
	else:
		if global_position.distance_to(_to_pos) > 12.0:
			global_position = _to_pos   # far off (just joined, or woke up at home): no slide across the map
		global_position = global_position.lerp(_to_pos, minf(1.0, delta * 10.0))
		_yaw = lerp_angle(_yaw, _to_yaw, minf(1.0, delta * 10.0))
	if _yaw != _yaw_shown:   # (turning the node moves all its parts: only when it really turned)
		_yaw_shown = _yaw
		rotation.y = _yaw
	# the moving parts: once per picture is enough (several ticks can run before one picture is drawn)
	_anim_dt += delta
	var f := Engine.get_process_frames()
	if f != _anim_frame:
		_anim_frame = f
		_animate(_anim_dt)
		_anim_dt = 0.0
	# nothing to do and nobody near for a second: stop working per tick (see _idle_look)
	_idle_t -= delta
	if _idle_t <= 0.0:
		_idle_t = IDLE_LOOK
		_idle_n = _idle_n + 1 if _can_idle() else 0
		if _idle_n >= 4:
			_idle_begin()


# ------------------------------------------------------------------------ idle: costs nothing until needed
const NEAR_THINK := 60.0   # host: a player this close to the den and it thinks every tick again (it notices at 20 m)
const NEAR_LOOK := 60.0    # the camera this close and it moves again (breathing, head, the sleeping "z Z z")
const IDLE_LOOK := 0.25    # seconds between two looks while it does nothing

var _idle := false
var _idle_t := 0.0
var _idle_n := 0
var _idle_beat := 0
var _idle_timer: Timer
var _anim_dt := 0.0
var _anim_frame := -1


## True when it stands at its den (or sleeps in the woods), has come to rest and nobody is near.
func _can_idle() -> bool:
	if st == "idle":
		if _sleep_k > 0.0:
			return false   # still getting up
	elif st != "away" or _sleep_k < 1.0:
		return false       # in a fight, running off or still lying down
	if _stagger > 0.0 or _swipe_k > 0.0 or _spd > 0.05:
		return false
	if multiplayer.is_server():
		if st == "idle":
			var hd := _home() - global_position
			hd.y = 0.0
			if hd.length() > 1.5:
				return false   # still on its way home
	elif global_position.distance_squared_to(_to_pos) > 0.0004 or absf(angle_difference(_yaw, _to_yaw)) > 0.01:
		return false           # a friend's PC: still moving to where the host says it is
	return not _someone_near()


func _someone_near() -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_squared_to(global_position) < NEAR_LOOK * NEAR_LOOK:
		return true
	if st == "idle" and multiplayer.is_server():   # asleep in the woods it notices nobody
		var home := _home()
		for n in get_tree().get_nodes_in_group("players"):
			var o := n as Node3D
			if o and o.global_position.distance_squared_to(home) < NEAR_THINK * NEAR_THINK:
				return true
	return false


func _idle_begin() -> void:
	if _idle_timer == null:
		_idle_timer = Timer.new()
		_idle_timer.wait_time = IDLE_LOOK
		_idle_timer.timeout.connect(_idle_look)
		add_child(_idle_timer)
		Net.peer_ready.connect(_on_peer_ready)
	_idle = true
	_idle_n = 0
	_idle_beat = 0
	set_physics_process(false)
	_idle_timer.start()
	if multiplayer.is_server():
		_tell_all()


func _idle_end() -> void:
	if not _idle:
		return
	_idle = false
	_idle_timer.stop()
	_last = global_position
	_idle_t = IDLE_LOOK
	set_physics_process(true)


## Four times a second while idle: is somebody near, or (host) did a new day start? Then back to work.
func _idle_look() -> void:
	if not _idle:
		_idle_timer.stop()
		return
	var host := multiplayer.is_server()
	var beaten_today: bool = CombatExt.bear_day != 0 and CombatExt.bear_day == Game.day
	if _someone_near() or (host and (st == "away") != beaten_today):
		_idle_end()
		return
	if host:
		_idle_beat += 1
		if _idle_beat >= 8:   # every 2 s: for lost packets (a friend who just joined is told at once)
			_idle_beat = 0
			_tell_all()


func _on_peer_ready(id: int) -> void:
	if _idle and multiplayer.is_server() and id != 1:
		bear_at.rpc_id(id, global_position, _yaw, st)


func _tell_all() -> void:
	for id in Net.targets():
		bear_at.rpc_id(id, global_position, _yaw, st)


func _animate(delta: float) -> void:
	_clock += delta
	if st != _prev_st:
		_on_state(_prev_st, st)
		_prev_st = st
	var moved := (global_position - _last)
	moved.y = 0.0
	_last = global_position
	var v := moved.length() / maxf(delta, 0.001)
	_spd = lerpf(_spd, minf(v, 10.0), 1.0 - exp(-8.0 * delta))
	_phase += moved.length() * 2.1 / S
	var walk_k := clampf(_spd / 3.0, 0.0, 1.0)
	var charge_k := clampf((_spd - 3.5) / 3.0, 0.0, 1.0)
	_sleep_k = move_toward(_sleep_k, 1.0 if st == "away" else 0.0, delta * 0.8)
	var sl := _ease(_sleep_k)
	if st == "swipe":
		_swipe_k = minf(1.0, _swipe_k + delta / SWIPE_TIME)
	else:
		_swipe_k = maxf(0.0, _swipe_k - delta * 3.0)
	# swat curve: rear up (0..0.45), paw sweeps down (0.45..0.7), settle back (0.7..1)
	var rear := sin(clampf(_swipe_k / 0.7, 0.0, 1.0) * PI) if st == "swipe" else _swipe_k * 0.6
	_stagger = maxf(0.0, _stagger - delta * 1.8)
	var stg := sin(_stagger * 18.0) * _stagger
	# body: bob with the steps, lean into a charge, rear up for a swat, sway when staggered, lie down asleep
	var bob := absf(sin(_phase)) * 0.06 * walk_k
	var breathe := sin(_clock * 1.6) * 0.5 + 0.5
	_vis.position.y = bob + rear * 0.32 - sl * 0.4 * S
	_vis.rotation.x = -rear * 0.42 + charge_k * 0.08 + stg * 0.1
	_vis.rotation.z = stg * 0.18 + sin(_clock * 0.9) * 0.015 * (1.0 - walk_k)
	_vis.scale = Vector3(1.0 + breathe * 0.02 * sl, 1.0 + breathe * 0.025 * (0.4 + sl), 1.0)
	# legs: diagonal pairs swing with the distance covered; fold under the body to sleep
	for i in _legs.size():
		var front := i < 2
		var ph := _phase + (PI if (i == 1 or i == 2) else 0.0)
		var a := sin(ph) * (0.5 + 0.2 * charge_k) * walk_k
		if front and rear > 0.0:
			a = lerpf(a, -0.5, rear)   # front legs lift off the ground when it rears up
		if i == 0 and st == "swipe":
			# the swatting paw: up and forward, then a fast sweep down
			var k := _swipe_k
			a = -1.7 * sin(clampf(k / 0.45, 0.0, 1.0) * PI * 0.5) if k < 0.45 else lerpf(-1.7, 0.5, _ease((k - 0.45) / 0.3))
		var fold := (-1.35 if front else 1.35) * sl
		_legs[i].rotation.x = lerpf(a, fold, sl)
		_legs[i].position = _leg_base[i] + Vector3(0, sl * 0.12, 0)
	# head: low and forward in a charge, up when it roars/rears, shakes when hit, rests on the paws asleep
	var look := sin(_clock * 0.7) * 0.25 * (1.0 - walk_k) * (1.0 - sl)
	_head.rotation.y = look + stg * 0.6
	_head.rotation.x = charge_k * 0.22 - rear * 0.35 + sl * 0.42 + (0.12 if st == "scared" else 0.0)
	_head.position = _head_base + Vector3(0, -sl * 0.18, sl * 0.12)
	if st == "scared":
		_vis.rotation.z += sin(_clock * 40.0) * 0.02   # trembles
	if _hb:   # --- art2 seat --- the skinned bear moves by its clips, not by turning its parts
		_vis.position = Vector3.ZERO
		_vis.rotation = Vector3(0, PI, 0)
		_vis.scale = Vector3.ONE
		_skinned_clips(walk_k, charge_k)
	# health bar: only while a fight is on
	var fighting := st != "away" and st != "flee" and (CombatExt.bear_hp < CombatExt.BEAR_HP or st == "charge" or st == "swipe" or st == "scared")
	_bar.visible = fighting
	if fighting:
		var cam := get_viewport().get_camera_3d()
		if cam:
			_bar.global_basis = cam.global_basis
		var k := clampf(float(CombatExt.bear_hp) / float(CombatExt.BEAR_HP), 0.0, 1.0)
		_bar_fill.scale.x = maxf(0.001, k)
		_bar_fill.position.x = -0.61 * (1.0 - k)
		_bar.position.y = 2.25 * S + rear * 0.6
	_zzz.visible = sl > 0.9
	if _zzz.visible:
		_zzz.position.y = 1.2 + sin(_clock * 1.2) * 0.1
		_zzz.modulate.a = 0.6 + 0.4 * sin(_clock * 1.6)
	# growls while it means business
	if st == "charge":
		_growl_t -= delta
		if _growl_t <= 0.0:
			_growl_t = 4.5 + fmod(_clock * 7.31, 2.0)
			SoundDirector.at("bear_growl", global_position + Vector3(0, 1.2, 0), 0.0, 0.95)


# --- art2 seat --- the remade bear (art_src/scripts/animals/bear.py): built when its model row is there; the part
# model stays hidden underneath as the fallback. Clips: Idle, Walk, Gallop (charge), Flee, Rear (scared by the air
# horn), Attack (the swat, held at the swat's own progress), Hit (staggered), Rest (asleep in the woods).
func _build_skinned() -> void:
	if not HumanBody.MODELS.has("bear") or not HumanBody.available():
		return
	var parts := _vis.get_children()
	_hb = HumanBody.new()
	_vis.add_child(_hb)
	_hb.build({"char": "bear"})
	if _hb.anim == null:
		_hb.queue_free()
		_hb = null
		return
	for c in parts:
		(c as Node3D).visible = false
	_hb.scale = Vector3.ONE * S


func _skinned_clips(walk_k: float, charge_k: float) -> void:
	if st == "swipe" or (_swipe_k > 0.0 and st != "away"):
		_hb._play("Attack", 0.0)
		_hb.anim.seek(_swipe_k * maxf(0.0, _hb.anim.current_animation_length - 0.02), true)
		return
	var gs := maxf(0.2, _spd / S)
	if _sleep_k > 0.5:
		_hb._play("Rest", 1.0)
	elif _stagger > 0.25:
		_hb._play("Hit", 1.0)
	elif st == "scared":
		_hb._play("Rear", 1.0)
	elif st == "flee":
		_hb._play("Flee", clampf(gs / maxf(0.5, _hb.stride_speed("Flee")), 0.5, HumanBody.MAX_RUN_RATE))
	elif charge_k > 0.3:
		_hb._play("Gallop", clampf(gs / maxf(0.5, _hb.stride_speed("Gallop")), 0.5, HumanBody.MAX_RUN_RATE))
	elif walk_k > 0.05:
		_hb._play("Walk", clampf(gs / maxf(0.3, _hb.stride_speed("Walk")), 0.4, 2.0))
	else:
		_hb._play("Idle", 1.0)


func _ease(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## A mood change, on every PC: the right sound for it.
func _on_state(from: String, to: String) -> void:
	var at := global_position + Vector3(0, 1.2, 0)
	if to == "charge" and from == "idle":
		SoundDirector.at("bear_roar", at, 0.0, 1.0)
		_growl_t = 3.0
	elif to == "swipe":
		_swipe_k = 0.0
		SoundDirector.at("bear_growl", at, 2.0, 1.12)
	elif to == "scared":
		SoundDirector.at("bear_growl", at, -2.0, 1.45)   # a high yelp
	elif to == "flee":
		SoundDirector.at("bear_roar", at, -3.0, 1.25)


func _host_tick(delta: float) -> void:
	var beaten_today: bool = CombatExt.bear_day != 0 and CombatExt.bear_day == Game.day
	_st_t -= delta
	_angry_t -= delta
	if st == "away":
		if not beaten_today:   # a new day: back in the den, healthy again
			CombatExt.bear_hp = CombatExt.BEAR_HP
			CombatExt.bear_day = 0
			global_position = _home()
			_helpers.clear()
			st = "idle"
			Game.ext_sync("combat")
	elif st == "flee":
		var to := _sleep_spot() - global_position
		to.y = 0.0
		if to.length() < 1.5 or _st_t <= 0.0:
			st = "away"   # lies down and falls asleep
		else:
			_step(to.normalized(), SPEED * 1.5, delta)
	elif beaten_today:
		st = "away"   # loaded a save from a day on which it was already chased off
		global_position = _sleep_spot()
	elif st == "swipe":
		if _swipe_target and is_instance_valid(_swipe_target):
			_face_smooth(_swipe_target.global_position - global_position, delta)
		if _st_t <= SWIPE_TIME - 0.45 and _swipe_target:
			# the paw comes down now
			var d := _swipe_target.global_position - global_position
			d.y = 0.0
			if d.length() < SWAT_REACH + 0.6:
				_swat(_swipe_target, d)
			_swipe_target = null
		if _st_t <= 0.0:
			st = "charge"
	elif st == "scared":
		var tgt0 := _nearest()
		if tgt0:
			var away := global_position - tgt0.global_position
			away.y = 0.0
			_step(away.normalized(), SPEED * 0.7, delta, true)
		if _st_t <= 0.0:
			st = "idle"
	else:
		var tgt := _nearest()
		if tgt:
			st = "charge"
			var d := tgt.global_position - global_position
			d.y = 0.0
			if d.length() > 2.8:   # stops a nose length away, not on top of the player
				_step(d.normalized(), SPEED, delta)
			else:
				_face_smooth(d, delta)
			if d.length() < SWAT_REACH and _now() >= _swat_t:
				st = "swipe"
				_st_t = SWIPE_TIME
				_swipe_target = tgt
				_swat_t = _now() + SWAT_GAP
		else:
			st = "idle"
			var hd := _home() - global_position
			hd.y = 0.0
			if hd.length() > 1.5:
				_step(hd.normalized(), SPEED * 0.45, delta)
	_send_t -= delta
	if _send_t <= 0.0:
		_send_t = 0.1
		for id in Net.targets():
			bear_at.rpc_id(id, global_position, _yaw, st)


func _face_smooth(dir: Vector3, delta: float) -> void:
	if dir.length() > 0.01:
		_yaw = lerp_angle(_yaw, atan2(-dir.x, -dir.z), 1.0 - exp(-9.0 * delta))


## Move along dir, steering AROUND tree trunks and other solid things (a ray ahead at chest height).
func _step(dir: Vector3, speed: float, delta: float, backwards: bool = false) -> void:
	var want := dir
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space:
		var best := INF
		var pick := 0.0
		for off: float in [_avoid, 0.0, 0.45, -0.45, 0.9, -0.9, 1.35, -1.35, 1.8, -1.8]:
			var dd := dir.rotated(Vector3.UP, off)
			if _clear(space, dd):
				var cost := absf(off) + absf(off - _avoid) * 0.5
				if cost < best:
					best = cost
					pick = off
		_avoid = lerpf(_avoid, pick, 1.0 - exp(-6.0 * delta)) if best < INF else _avoid
		want = dir.rotated(Vector3.UP, _avoid)
	if backwards:
		_face_smooth(-dir, delta)
	else:
		_face_smooth(want, delta)
	var move := want if backwards else CombatExt.forward(_yaw).lerp(want, 0.35).normalized()
	var p := global_position + move * speed * delta
	p.y = MapBuilder.height(p.x, p.z)
	global_position = p


func _clear(space: PhysicsDirectSpaceState3D, dir: Vector3) -> bool:
	for side: float in [-0.55, 0.55]:
		var from := global_position + Vector3(0, 0.9, 0) + dir.cross(Vector3.UP) * side
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 2.8)
		q.collide_with_areas = false
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and hit.collider is StaticBody3D:
			return false
	return true


func _nearest() -> Player:
	# a shooter it is angry with comes first, a little outside the woods too
	if _angry_at != null and is_instance_valid(_angry_at) and _angry_t > 0.0:
		var a := _angry_at
		if Net.players.has(a.peer_id) and a.state == "walk" and a.seat_vehicle == null and a.global_position.distance_to(_home()) < ANGRY_LEASH:
			return a
	var best: Player = null
	var best_d := SIGHT
	var home := _home()
	for n in get_tree().get_nodes_in_group("players"):
		var o := n as Player
		if o == null or not Net.players.has(o.peer_id) or o.state != "walk" or o.seat_vehicle != null:
			continue
		if o.global_position.distance_to(home) > LEASH:
			continue
		var d := o.global_position.distance_to(global_position)
		if d < best_d:
			best = o
			best_d = d
	return best


func _swat(tgt: Player, d: Vector3) -> void:
	var cn := CombatExt.net(get_tree())
	if cn == null:
		return
	var dir := d.normalized() if d.length() > 0.01 else CombatExt.forward(_yaw)
	if cn.host_swat(tgt, dir * CombatExt.PUSH + Vector3(0.0, CombatExt.PUSH_UP, 0.0), global_position):
		print("[combat] bear swatted ", tgt.peer_id)


## Host: a player swung their gear (or fists). True when it landed on the bear.
func host_punched(att: Player, yaw: float, gear: String = "") -> bool:
	if st == "flee" or st == "away":
		return false
	var s := CombatGear.stats(gear)
	var d := global_position - att.global_position
	if absf(d.y) > 3.0:
		return false
	d.y = 0.0
	var reach := float(s.reach) + (PUNCH_REACH - 1.0 if String(s.kind) != "melee" else PUNCH_REACH - CombatExt.REACH + 1.0)
	if d.length() > reach:
		return false
	var cone := float(s.cone) if String(s.kind) != "melee" else CombatExt.FACING
	if String(s.kind) == "shot":
		cone = minf(cone, 0.85)   # the bear is a big target
	if d.length() > 0.3 and CombatExt.forward(yaw).dot(d.normalized()) < cone:
		return false
	_helpers[att.peer_id] = true
	_idle_end()
	if String(s.kind) == "horn":
		st = "scared"
		_st_t = 3.0
		_swipe_target = null
		_swat_t = maxf(_swat_t, _now() + 3.5)
		print("[combat] bear scared by the horn")
		return true
	CombatExt.bear_hp = maxi(0, CombatExt.bear_hp - maxi(1, int(s.bear)) * CombatExt.HP_PER_BOP)
	_swat_t = maxf(_swat_t, _now() + 0.7)   # a hit makes it flinch
	_hurt(att)
	return true


## Host: a shot landed on the bear (scripts/ext/combat/gun_net.gd checked it). dmg = hit points;
## scare = seconds it backs off (flare, firework). A shot makes it angry with the shooter: it comes for
## them even a little outside its woods, so shooting it from afar is no free win. True when it counted.
func host_shot(att: Player, dmg: int, scare: float = 0.0) -> bool:
	if st == "flee" or st == "away" or att == null:
		return false
	_helpers[att.peer_id] = true
	_idle_end()
	_angry_at = att
	_angry_t = ANGRY_TIME
	if scare > 0.0 and st != "scared":
		st = "scared"
		_st_t = scare
		_swipe_target = null
		_swat_t = maxf(_swat_t, _now() + scare + 0.5)
	if dmg <= 0:
		# too far away to hurt it: it only growls and comes for you
		for id in Net.targets():
			bear_fx.rpc_id(id, -CombatExt.bear_hp - 1)
		bear_fx(-CombatExt.bear_hp - 1)
		return true
	CombatExt.bear_hp = maxi(0, CombatExt.bear_hp - dmg)
	_swat_t = maxf(_swat_t, _now() + 0.25)   # a shot makes it flinch, a little
	_hurt(att)
	return true


## After a hit (gear or gun): tell everyone, and when its health is gone it runs off and pays.
func _hurt(_att: Player) -> void:
	var hp: int = CombatExt.bear_hp
	for id in Net.targets():
		bear_fx.rpc_id(id, hp)
	bear_fx(hp)
	if hp <= 0:
		st = "flee"
		_st_t = 14.0
		_swipe_target = null
		CombatExt.bear_day = Game.day
		var names: Array = []
		for pid: int in _helpers:
			if Net.players.has(pid):
				names.append(Net.player_name(pid))
		var pay: int = CombatExt.BEAR_REWARD + CombatExt.BEAR_HELPER * names.size()
		Game.wallet += pay
		Game._mark("econ")
		Game._announce("The bear ran off into the woods! Thanks to %s the ranch gets $%d." % [", ".join(names) if not names.is_empty() else "you", int(pay / 100.0)])
		print("[combat] bear beaten, reward paid %d for %d helpers" % [pay, names.size()])
		_helpers.clear()
		_angry_at = null
	Game.ext_sync("combat")


func _other(p: Player) -> Player:
	for n in get_tree().get_nodes_in_group("players"):
		var o := n as Player
		if o and o != p and Net.players.has(o.peer_id):
			return o
	return null


## Host -> everyone else: where the bear is and what it is doing.
@rpc("authority", "call_remote", "unreliable")
func bear_at(pos: Vector3, yaw: float, state: String) -> void:
	if not pos.is_finite() or not is_finite(yaw):
		return
	if not (state in STATES):
		return
	if _idle and (state != st or pos.distance_squared_to(_to_pos) > 0.0004 or absf(angle_difference(yaw, _to_yaw)) > 0.01):
		_idle_end()   # something new: back to work
	_to_pos = pos
	_to_yaw = yaw
	st = state


## Host -> everyone: a hit landed on the bear.
@rpc("authority", "call_remote", "reliable")
func bear_fx(hp: int) -> void:
	_idle_end()
	if hp < 0:
		# a shot from too far: no damage, an angry growl
		SoundDirector.at("bear_growl", global_position + Vector3(0, 1.2, 0), 3.0, 0.9)
		_stagger = 0.3
		return
	_stagger = 1.0
	var at := global_position + Vector3(0, 1.6, 0)
	var w := get_parent()
	Burst.spawn(w, at, Color("#ffd23f"), 14, 5.0, 0.16, 0.55, -7.0, 2.0)
	SoundDirector.at("punch_big", at, 0.0, 0.8)
	var cn := CombatExt.net(get_tree())
	if cn:
		cn._bonk_label(w, at + Vector3(0, 1.0, 0))
	if hp <= 0:
		Burst.spawn(w, at, Color("#ffffff"), 18, 4.0, 0.22, 0.9, -3.0, 0.6)
		if is_instance_valid(NavExt.hud) and String(NavExt.hud.dest_id) == "combat_bear":
			NavExt.stop_guiding()


func _aim(cam: Camera3D, p: Player, turn: float = 0.5) -> void:
	# like the player's own view: a little behind and beside the player, looking at the bear
	var d := global_position - p.global_position
	d.y = 0.0
	var dir := d.normalized() if d.length() > 0.2 else Vector3(-1, 0, 0)
	var c := p.global_position - dir.rotated(Vector3.UP, turn) * 4.6
	c.y = maxf(MapBuilder.height(c.x, c.z), p.global_position.y) + 2.3
	cam.global_position = c
	cam.look_at((global_position + p.global_position) * 0.5 + Vector3(0, 1.0, 0))


# ======================================================================== test + pictures
## `--shot ext_combat_bear` on a host AND on a joined friend: both walk into Bear Woods, the bear swats,
## both hit it until it runs off, the reward arrives, and (host) it is back the next day.
## The friend may join late (while the fight is on): it must see the bear's real health.
func bear_test(main: Node, p: Player) -> void:
	var tree := get_tree()
	var who := "host" if multiplayer.is_server() else "friend"
	var other: Player = null
	if multiplayer.is_server():
		# the host fights with the ranch's new bat, and starts alone: the friend joins in the middle
		Game.inventory["w_bat"] = 1
		CombatExt.held["1"] = "w_bat"
		Game._mark("econ")
		Game.ext_sync("combat")
	else:
		for i in 1500:
			other = _other(p)
			if other:
				break
			await tree.create_timer(0.1).timeout
		if other == null:
			print("[combat] BEAR FAIL: no host")
			tree.quit()
			return
		await tree.create_timer(0.5).timeout
		var late_ok := CombatExt.bear_hp < CombatExt.BEAR_HP and CombatExt.bear_hp > 0 and st != "away"
		print("[combat] BEAR friend joined late: sees bear hp %d of %d, state %s %s" % [CombatExt.bear_hp, CombatExt.BEAR_HP, st, "OK" if late_ok else "FAIL"])
	await tree.create_timer(1.5).timeout
	var cam: Camera3D = null
	if DisplayServer.get_name() != "headless":
		cam = Camera3D.new()
		cam.fov = 50
		get_parent().add_child(cam)
		main._attach_fx(cam)
		cam.current = true
		Game.minutes = 11.5 * 60.0
		var sg: Vector3 = global_position
		cam.global_position = sg + Vector3(5.0, 1.8, 3.0)
		cam.look_at(sg + Vector3(0, 0.9, 0))
		await tree.create_timer(0.5).timeout
		main._save_shot("0_idle")
		await tree.create_timer(0.2).timeout
	var wallet0: int = Game.wallet
	var side := 3.0 if multiplayer.is_server() else -3.0
	p.global_position = _home() + Vector3(9.0, 0.3, side) if multiplayer.is_server() else global_position + Vector3(2.2, 0.3, -1.0)
	p.velocity = Vector3.ZERO
	# 1) the bear comes, rears up and swats me over
	var swatted := false
	var swipe_seen := false
	for i in 250:
		if st == "swipe":
			swipe_seen = true
			if cam and i > 2:
				_aim(cam, p, 0.9)
				main._save_shot("1b_swipe")
		if p.state == "ragdoll":
			swatted = true
			break
		if cam and (i == 3 or i == 9):
			_aim(cam, p)
		if cam and i == 10:
			main._save_shot("1_charge")
		await tree.create_timer(0.1).timeout
	print("[combat] BEAR %s was swatted over OK (swipe seen %s)" % [who, swipe_seen] if swatted else "[combat] BEAR FAIL: %s was never swatted" % who)
	if cam and swatted:
		_aim(cam, p)
		await tree.create_timer(0.35).timeout
		main._save_shot("2_swat")
	# 2) get up and hit it until it runs off (the host uses the gear it holds, the friend bare fists)
	var cn := CombatExt.net(tree)
	var shots_n := 0
	var hp_low := CombatExt.bear_hp
	for i in 2400:
		if st == "flee" or st == "away":
			break
		if other == null:
			other = _other(p)
		var hold := multiplayer.is_server() and CombatExt.bear_hp <= CombatExt.BEAR_HP / 2 and i < 2200 and (other == null or not _helpers.has(other.peer_id))
		if hold and i % 50 == 0:
			print("[combat] BEAR host waits for the friend, bear hp %d" % CombatExt.bear_hp)
		if p.state == "walk" and not hold:
			var d := global_position - p.global_position
			d.y = 0.0
			if d.length() > 3.3:
				p.global_position = global_position + Vector3(2.8, 0.2, side * 0.4)
				p.velocity = Vector3.ZERO
				d = global_position - p.global_position
				d.y = 0.0
			p._yaw = atan2(-d.x, -d.z)
			p._facing = p._yaw
			cn.try_punch()
			if cam and shots_n < 3 and CombatExt.bear_hp < CombatExt.BEAR_HP:
				shots_n += 1
				_aim(cam, p, [0.5, -0.6, 1.2][shots_n - 1])
				await tree.create_timer(0.18).timeout
				main._save_shot("3_hit%d" % shots_n)
		hp_low = mini(hp_low, CombatExt.bear_hp)
		await tree.create_timer(0.1).timeout
	var beaten := st == "flee" or st == "away"
	if cam and beaten:
		_aim(cam, p)
		await tree.create_timer(0.8).timeout
		main._save_shot("4_runs_off")
	await tree.create_timer(2.0).timeout
	var paid: bool = Game.wallet >= wallet0 + CombatExt.BEAR_REWARD
	if beaten and paid and CombatExt.bear_hp == 0:
		print("[combat] BEAR %s saw it run off and the reward arrive OK (wallet +%d)" % [who, Game.wallet - wallet0])
	else:
		print("[combat] BEAR FAIL: %s beaten=%s paid=%s hp=%d" % [who, beaten, paid, CombatExt.bear_hp])
	# 3) it naps in the woods; host: the next day it is back
	var slept := false
	for i in 200:
		if st == "away":
			slept = true
			break
		await tree.create_timer(0.1).timeout
	print("[combat] BEAR %s saw it fall asleep in the woods %s" % [who, "OK" if slept else "FAIL"])
	if cam and slept:
		await tree.create_timer(2.5).timeout
		cam.global_position = global_position + Vector3(6.5, 1.5, 1.5)
		cam.look_at(global_position + Vector3(0, 0.5, 0))
		await tree.create_timer(0.3).timeout
		main._save_shot("5_asleep")
	if multiplayer.is_server():
		await tree.create_timer(4.0).timeout
		var away_ok := st == "away"
		Game.day += 1
		await tree.create_timer(1.0).timeout
		if away_ok and st != "away" and CombatExt.bear_hp == CombatExt.BEAR_HP:
			print("[combat] BEAR is back the next day OK")
		else:
			print("[combat] BEAR FAIL: next day away_ok=%s st=%s hp=%d" % [away_ok, st, CombatExt.bear_hp])
		if swatted and beaten and paid and slept:
			print("[combat] BEAR HOST PASS")
	else:
		var back := false
		for i in 160:
			if st != "away" and st != "flee" and CombatExt.bear_hp == CombatExt.BEAR_HP:
				back = true
				break
			await tree.create_timer(0.1).timeout
		print("[combat] BEAR friend saw it come back OK" if back else "[combat] BEAR FAIL: friend never saw it come back")
		if swatted and beaten and paid and back and slept:
			print("[combat] BEAR FRIEND PASS")
	await tree.create_timer(2.0).timeout
	tree.quit()
