extends Node
## Simple random bot for stress tests (--bot). Walks, drives, throws snowballs, farms, buys.
## With `--bot-work` it also clears wild land and shoots (see _chop and _shoot).

var move_input := Vector2.ZERO
var want_jump := false
var want_sprint := false
var want_yaw := 0.0
var want_throw := false
var car_throttle := 0.0
var car_brake := 0.0
var car_steer := 0.0

var task := "wander"
var task_t := 0.0
var _t := 0.0
var _target: Node3D = null
var _rng := RandomNumberGenerator.new()


## `--bot-work` (with --bot): the bot also clears wild land (fells trees, takes logs, digs stumps, breaks
## rocks) and shoots (takes a gun the ranch owns, reloads, fires at the nearest friend or straight ahead).
## On the host the ranch gets two guns and ammo for it at the start. Counts go to the log every minute.
var _work := false
var _land_uid := -1
var _act_t := 0.0
var _n_swings := 0
var _n_shots := 0
var _work_log_t := 0.0


func _ready() -> void:
	_rng.randomize()
	want_yaw = _rng.randf() * TAU
	_work = OS.get_cmdline_user_args().has("--bot-work")
	if _work and multiplayer.is_server() and CombatExt.ON and CombatExt.GUNS:
		for id: String in ["g_pistol", "g_pump"]:
			Game.inventory[id] = 1
		for am: String in ["am_pistol", "am_shell"]:
			Game.inventory[am] = 3000
		Game._mark("econ")
	_pick()


func _player() -> Player:
	return get_parent() as Player


func _pick() -> void:
	if _work and GunNet.inst != null:
		GunNet.inst.test_aim = -1   # the gun goes away between tasks
		GunNet.inst.test_point = Vector3.INF
	_land_uid = -1
	var r := _rng.randf()
	if _work and r < 0.22:
		task = "chop"
		task_t = _rng.randf_range(15.0, 30.0)
		_target = null
		want_throw = false
		return
	if _work and r < 0.44:
		task = "shoot"
		task_t = _rng.randf_range(8.0, 16.0)
		_target = null
		want_throw = false
		return
	r = _rng.randf()
	if r < 0.3:
		task = "wander"
	elif r < 0.5:
		task = "car"
	elif r < 0.65:
		task = "snowball"
	elif r < 0.85:
		task = "farm"
	elif r < 0.93:
		task = "shop"
	else:
		task = "flop"
	task_t = _rng.randf_range(6.0, 16.0) if task != "car" else _rng.randf_range(15.0, 30.0)
	_target = null
	want_throw = false


var _dt_state := 0
var _log_t := 0.0


func _drive_test(p: Player, delta: float) -> void:
	# scripted test: enter the given vehicle, accelerate, hard turn, handbrake drift, burnout
	if not p.seat_vehicle:
		var v: Node = null
		for n in get_tree().get_nodes_in_group("vehicles"):
			if n.vtype == Settings.cl_drive_test:
				v = n
		if v and fmod(_t, 1.0) < delta:
			p.global_position = (v as Node3D).global_position + Vector3(3, 0.5, 0)
			Game.request("enter_vehicle", [String(v.name)])
		return
	var tt := _t
	car_throttle = 0.0
	car_brake = 0.0
	car_steer = 0.0
	var hb := false
	if tt < 8.0:
		car_throttle = 1.0
	elif tt < 11.0:
		car_throttle = 1.0
		car_steer = 1.0
	elif tt < 13.0:
		car_throttle = 1.0
		car_steer = 1.0
		hb = true
	elif tt < 15.0:
		car_brake = 1.0
	elif tt < 19.0:
		car_throttle = 1.0
		car_brake = 1.0
		car_steer = 1.0
	elif tt < 26.0:
		car_throttle = 1.0
		car_steer = sin(tt * 2.5)
	(p.seat_vehicle as Vehicle).handbrake = hb
	_log_t += delta
	if _log_t > 0.5:
		_log_t = 0.0
		var car := p.seat_vehicle as Vehicle
		print("[drive] t=%.1f speed=%.1f km/h up=%.2f drift=%.2f burnout=%s pos=%s grounded=%d lines=%.2f" % [tt, car.linear_velocity.length() * 3.6, car.global_transform.basis.y.dot(Vector3.UP), car.drift_amount, car.is_burnout, str(car.global_position.round()), car.wheels.filter(func(w: Dictionary) -> bool: return w.grounded).size(), p._pfx.speed_lines() if p._pfx != null else -1.0])


func _physics_process(delta: float) -> void:
	var p := _player()
	if p == null:
		return
	_t += delta
	if Settings.cl_drive_test != "":
		_drive_test(p, delta)
		return
	task_t -= delta
	want_jump = false
	if p.seat_vehicle:
		_drive(p, delta)
		if task_t <= 0.0:
			p.do_interact_bot()  # get out
			_pick()
		return
	car_throttle = 0.0
	car_brake = 0.0
	if task_t <= 0.0:
		_pick()
	match task:
		"wander":
			if fmod(_t, 3.0) < delta:
				want_yaw += _rng.randf_range(-1.5, 1.5)
			move_input = Vector2(0, -1)
			want_sprint = _rng.randf() < 0.3
			if _rng.randf() < 0.01:
				want_jump = true
		"car":
			if _target == null or not is_instance_valid(_target):
				_target = _nearest(p, "vehicles")
			_walk_to(p, _target, 3.0)
		"snowball":
			var other := _nearest(p, "players", true)
			if other:
				var to := other.global_position - p.global_position
				want_yaw = atan2(-to.x, -to.z)
				move_input = Vector2.ZERO if to.length() < 14.0 else Vector2(0, -1)
				want_throw = fmod(_t, 2.0) < 1.2 * _rng.randf_range(0.5, 1.0)
				if to.length() < 1.8 and _rng.randf() < 0.02:
					p._shove()
				elif _rng.randf() < 0.003:
					p._emote("cheer")
			else:
				task_t = 0.0
		"farm":
			if _target == null or not is_instance_valid(_target):
				var w := get_tree().get_first_node_in_group("world")
				if w:
					_target = w.plot_nodes[_rng.randi() % w.plot_nodes.size()]
			_walk_to(p, _target, 1.2)
		"shop":
			Game.request("drop_carry")
			Game.request("buy", ["general", ["seed_carrot", "seed_potato", "seed_wheat"][_rng.randi() % 3], 1])
			if _rng.randf() < 0.5:
				Game.request("sell_all", ["stand"])
			task_t = 0.0
		"flop":
			if p.state == "walk":
				p.start_ragdoll_local(p.velocity, Vector3(0, 30, 0))
			task_t = 0.0
		"chop":
			_chop(p, delta)
		"shoot":
			_shoot(p, delta)
	if _work:
		_work_log_t += delta
		if _work_log_t >= 60.0:
			_work_log_t = 0.0
			print("[botwork] %s: %d swings, %d shots so far; land %s wood=%d stone=%d" % [p.display_name, _n_swings, _n_shots, str(LandExt.claimed().count(true)) + " parcels claimed", int(Game.inventory.get("wood", 0)), int(Game.inventory.get("stone", 0))])


## --bot-work: stand at a tree / stump / rock of a parcel that can be worked and do what a player does with E.
func _chop(p: Player, delta: float) -> void:
	var ctl := LandCtl.inst
	if not LandExt.ON or ctl == null or p.state != "walk":
		move_input = Vector2.ZERO
		return
	move_input = Vector2.ZERO
	if _land_uid < 0 or LandExt.phase(_land_uid) == LandExt.GONE:
		_land_uid = -1
		var open: Array = []
		for i in LandPlan.count():
			if LandExt.workable(i):
				for it: Dictionary in LandPlan.items(i):
					if LandExt.phase(int(it.uid)) != LandExt.GONE:
						open.append(int(it.uid))
		if open.is_empty():
			task_t = 0.0
			return
		_land_uid = int(open[_rng.randi() % open.size()])
		_act_t = 0.5
	var it2 := LandPlan.item(_land_uid)
	var kind := LandExt.blow_kind(_land_uid)
	var at: Vector2 = it2.pos
	if kind == "":
		at = LandExt.logs_spot(_land_uid)   # only the logs are left
	var stand := at + Vector2(1.5, 0.6)
	if Vector2(p.global_position.x, p.global_position.z).distance_to(stand) > 0.8:
		p.global_position = Vector3(stand.x, MapBuilder.height(stand.x, stand.y) + 0.3, stand.y)
		p.velocity = Vector3.ZERO
	want_yaw = atan2(-(at.x - stand.x), -(at.y - stand.y))
	_act_t -= delta
	if _act_t > 0.0:
		return
	_act_t = LandCtl.SWING_T + 0.25
	if kind != "":
		ctl.use(p, _land_uid, kind)
		_n_swings += 1
	else:
		ctl.use(p, _land_uid, "logs")


## --bot-work: take a gun the ranch owns, load it, fire at the nearest friend (or straight ahead).
func _shoot(p: Player, delta: float) -> void:
	var gn := GunNet.inst
	if gn == null or p.state != "walk":
		move_input = Vector2.ZERO
		return
	move_input = Vector2.ZERO
	_act_t -= delta
	var gun := gn.gun_shown(p)
	if gun == "":
		if _act_t <= 0.0:
			_act_t = 1.5
			for id: String in GunDefs.LIST:
				if CombatGear.owned(id) and _rng.randf() < 0.6:
					Game.request("combat_hold", [CombatGear.index_of(id)])
					break
		return
	var other := _nearest(p, "players", true)
	var aim := p.global_position + CombatExt.forward(want_yaw) * 20.0 + Vector3(0, 1.2, 0)
	if other and other.global_position.distance_to(p.global_position) < 40.0:
		aim = other.global_position + Vector3(0, 1.1, 0)
		var to := other.global_position - p.global_position
		want_yaw = atan2(-to.x, -to.z)
	gn.test_aim = 1
	gn.test_point = aim
	if _act_t > 0.0:
		return
	_act_t = 0.7
	if gn.shown_loaded(gun) <= 0:
		gn.try_reload()
		_act_t = 3.5
	elif gn.try_fire():
		_n_shots += 1


func _walk_to(p: Player, target: Node3D, reach: float) -> void:
	if target == null:
		task_t = 0.0
		return
	var to := target.global_position - p.global_position
	to.y = 0.0
	want_yaw = atan2(-to.x, -to.z)
	if to.length() > reach:
		move_input = Vector2(0, -1)
		want_sprint = to.length() > 10.0
		if p.is_on_wall():
			want_jump = true
	else:
		move_input = Vector2.ZERO
		p.do_interact_bot()
		if task != "car":
			task_t = minf(task_t, 1.0)


func _drive(p: Player, _delta: float) -> void:
	if p.seat_index != 0:
		return
	car_throttle = 0.8 if fmod(_t, 7.0) < 5.5 else 0.0
	car_brake = 1.0 if fmod(_t, 7.0) > 6.3 else 0.0
	car_steer = sin(_t * 0.7) * 0.8


func _nearest(p: Player, group: String, exclude_self: bool = false) -> Node3D:
	var best: Node3D = null
	var bd := 1e9
	for n in get_tree().get_nodes_in_group(group):
		if exclude_self and n == p:
			continue
		var d := (n as Node3D).global_position.distance_to(p.global_position)
		if d < bd:
			bd = d
			best = n
	return best
