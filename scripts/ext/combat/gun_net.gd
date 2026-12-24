class_name GunNet
extends Node
## Guns on the network (combat seat). One per world, fixed name "GunNet", built by CombatExt.build on
## every PC so the remote calls find it everywhere.
## The shooter owns the aim: their PC shows the shot at once (flash, tracer, sound, impact) and tells the
## host what it hit. The HOST checks every shot (the gun is held and owned, there is a round loaded, not
## faster than the gun fires, the muzzle is at the shooter, the hit point is on the aimed line and in
## range, nothing solid in between on the host's own world, the target really stands there), takes the
## round out of the ranch storage and decides the result: a friend tumbles (knock-overs on, not in a safe
## place), the bear loses health, a range target scores. Then everyone else sees the shot.
## Ammo: rounds in the ranch storage ("am_*"), loaded per player per gun (the host counts both).
## Nothing here runs per picture while no gun is out.

static var inst: GunNet = null

var fx: GunFx
var audio: GunAudio
var hud: GunHud
var _poses: Dictionary = {}       # player instance id -> GunPose
var _models: Dictionary = {}      # player instance id -> gun model node

# ---- the local player
var _seq := 0
var _next_shot := 0.0
var _queued := false
var _mag: Dictionary = {}         # gun id -> rounds loaded, as the host last said
var _pending: Array = []          # [seq, gun id]: my shots the host has not answered yet
var _reload_gun := ""
var _reload_start := 0.0
var _reload_len := 0.0
var _reload_n := 0
var _aim_k := 0.0
var _aiming := false
var _pitch := 0.0
var _sent := [false, 0.0, 0.0]    # aiming, pitch, time sent
var _cam_on := false
var _cam_kick := 0.0
var _last_yaw := 0.0
var _bloom := 0.0
var _hit_t := 0.0
var _toast_t := 0.0
var _gun_was := ""
## tests and pictures: -1 = the mouse decides; 0 / 1 = aim off / on
var test_aim := -1
## tests and pictures: aim at this point instead of the crosshair
var test_point := Vector3.INF
## tests and pictures: no HUD (wide pictures)
var hide_hud := false

# ---- the host
var _h_mag: Dictionary = {}       # peer -> {gun id: rounds loaded}
var _h_last: Dictionary = {}      # peer -> time of the last accepted shot
var _h_reload: Dictionary = {}    # peer -> [gun id, start, rounds planned, seconds]
var _h_flood: Dictionary = {}     # peer -> [window ms, count]
var _h_later: Array = []          # [time, callable]: slow shots that land later
var _loan_t := 0.0
var stats_shots := 0              # (tests) shots the host accepted
var stats_refused := 0            # (tests) shots the host refused
var stats_seen := 0               # (tests) other players' shots shown on this PC

const MASK_SHOT := 1 | 4 | 128    # world, vehicles, other players' bodies


func _ready() -> void:
	inst = self
	process_priority = 50             # after the player has moved its camera: we adjust it
	audio = GunAudio.new()
	add_child(audio)
	hud = GunHud.new()
	add_child(hud)
	set_process(false)                # asleep until somebody holds a gun (see wake())
	Game.ext_changed.connect(func(seat: String) -> void:
		if seat == "combat":
			_recount())
	fx = GunFx.new()
	get_parent().add_child.call_deferred(fx)
	Net.peer_left.connect(_on_peer_left)


func _exit_tree() -> void:
	if inst == self:
		inst = null


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _local() -> Player:
	return get_tree().get_first_node_in_group("local_player") as Player


func _on_peer_left(id: int) -> void:
	_h_mag.erase(id)
	_h_last.erase(id)
	_h_reload.erase(id)


# ======================================================================== who holds what
## The gun this player has out right now ("" = none, or hidden: driving, carrying, a tool in the hand).
func gun_shown(p: Player) -> String:
	if p == null:
		return ""
	var id := CombatExt.held_by(p.peer_id)
	if not GunDefs.is_gun(id):
		return ""
	if (p._hand_item != null and is_instance_valid(p._hand_item)) or p.carrying != "" or p.seat_vehicle != null:
		return ""
	return id


## Player hooks (scenes/player/player.gd): a gun is out, so the mouse buttons aim and fire it.
static func in_hand(p: Player) -> bool:
	return inst != null and inst._any_gun and inst.gun_shown(p) != ""


## Player hook: while aiming the body turns with the camera.
static func faces_aim(p: Player) -> bool:
	return inst != null and inst._any_gun and p != null and p.is_local and inst._aiming and inst.gun_shown(p) != ""


## Is any gun held by anybody? (the player hooks and this node do nothing at all while not)
var _any_gun := false


func _recount() -> void:
	_any_gun = false
	for k in CombatExt.held:
		if GunDefs.is_gun(String(CombatExt.held[k])):
			_any_gun = true
			break
	if _any_gun or not CombatExt.loans.is_empty():
		wake()


## Work every picture again (a gun came out, a reload or a slow shot is under way on the host).
func wake() -> void:
	if not is_processing():
		set_process(true)


## Nothing left to do: no gun in my hands and (host) nothing waiting.
func _idle() -> bool:
	if _gun_was != "" or _cam_on:
		return false
	if GunDefs.is_gun(CombatExt.held_by(Net.my_id())):
		return false
	if multiplayer.is_server() and not (_h_reload.is_empty() and _h_later.is_empty() and CombatExt.loans.is_empty()):
		return false
	return true


## A gun model goes into a player's right hand (CombatNet shows the held gear; it calls this for guns).
func attach(o: Player, id: String) -> Node3D:
	var r := o.rig
	if r == null or r.wrists.size() < 2:
		return null
	var m := GunModels.model(id)
	if m == null:
		return null
	r.wrists[1].add_child(m)
	var key := o.get_instance_id()
	if r.human != null and not r.human.is_animal:
		var pose := GunPose.make(r.human, m, id)
		m.transform = pose.seat_transform()
		r.human.set_grip(1, 1.0, m.transform)
		r.human.hold_pose = pose
		_poses[key] = pose
	else:
		# animals (and the old part rig) carry it in the mouth / fist, barrel forward
		m.position = Vector3(0, -0.02, 0.05)
		m.rotation = Vector3(0, PI, 0)
		m.scale = Vector3.ONE * 0.8
	_models[key] = m
	_any_gun = true
	wake()
	return m


func detach(o: Player) -> void:
	var key := o.get_instance_id()
	_models.erase(key)
	_recount()
	var pose: GunPose = _poses.get(key)
	if pose == null:
		return
	pose.active = false
	_poses.erase(key)
	# the arms ease back down with the last pose, then it is forgotten
	var body: HumanBody = o.rig.human if o.rig else null
	if body:
		get_tree().create_timer(0.6).timeout.connect(func() -> void:
			if is_instance_valid(body) and body.hold_pose == pose:
				body.hold_pose = null)


## CombatNet: the gun is hidden (driving, carrying) or back in the hand.
func set_active(o: Player, on: bool) -> void:
	var pose: GunPose = _poses.get(o.get_instance_id())
	if pose:
		pose.active = on


func pose_of(o: Player) -> GunPose:
	return _poses.get(o.get_instance_id()) if o else null


func model_of(o: Player) -> Node3D:
	var m: Node3D = _models.get(o.get_instance_id()) if o else null
	return m if m != null and is_instance_valid(m) else null


func muzzle_of(o: Player) -> Vector3:
	var m := model_of(o)
	if m and m.is_inside_tree():
		return GunModels.muzzle(m).global_position
	return o.global_position + Vector3(0, 1.4, 0) + CombatExt.forward(o.rotation.y) * 0.5


# ======================================================================== the local player, every picture
func _process(delta: float) -> void:
	_host_tick()
	var p := _local()
	var gun := gun_shown(p)
	if gun == "" or p.is_bot and test_aim < 0:
		if _gun_was != "":
			_put_away(p)
		if _idle():
			set_process(false)
		return
	if gun != _gun_was:
		_gun_was = gun
		_reload_gun = ""
	var s := GunDefs.stats(gun)
	var now := _now()
	var want_aim := false
	if test_aim >= 0:
		want_aim = test_aim == 1
	elif not p.ui_blocked() and not (p.build != null and p.build.active):
		want_aim = Input.is_action_pressed("shove")   # not while building: there the right mouse button takes a piece down
	if p.state != "walk":
		want_aim = false
	_aiming = want_aim
	_aim_k = move_toward(_aim_k, 1.0 if want_aim else 0.0, delta / 0.16)
	# where the shot would go: the crosshair, seen from the chest
	var chest := p.global_position + Vector3(0, 1.45, 0)
	var pt := _aim_point(p, float(s.range))
	var ad := (pt - chest).normalized()
	_pitch = lerpf(_pitch, clampf(asin(clampf(ad.y, -1.0, 1.0)), -1.0, 1.0), 1.0 - exp(-18.0 * delta)) if want_aim else lerpf(_pitch, 0.0, 1.0 - exp(-6.0 * delta))
	var pose := pose_of(p)
	if pose:
		pose.aiming = want_aim
		pose.pitch = _pitch
	if _queued and now >= _next_shot:
		_queued = false
		try_fire()
	if _reload_gun != "" and now >= _reload_start + _reload_len:
		# the host's answer brings the real count; until then show what it will be
		_mag[_reload_gun] = mini(int(_mag.get(_reload_gun, 0)) + _reload_n, int(GunDefs.stats(_reload_gun).mag))
		_reload_gun = ""
	_camera(p, delta, gun)
	_bloom = maxf(0.0, _bloom - delta * 3.0)
	_hit_t = maxf(0.0, _hit_t - delta)
	_hud(p, gun, s)
	_send_aim(now)


func _put_away(p: Player) -> void:
	_gun_was = ""
	_aiming = false
	_aim_k = 0.0
	_reload_gun = ""
	hud.show_gun(false)
	if p and _cam_on:
		if p.spring:
			p.spring.position = Vector3.ZERO
		_cam_on = false
	_send_aim(_now(), true)


## The point the crosshair is on (the camera's middle ray), never something between camera and player.
func _aim_point(p: Player, reach: float) -> Vector3:
	if test_point.is_finite():
		return test_point
	var chest := p.global_position + Vector3(0, 1.45, 0)
	var cam := p.camera
	if cam == null or not cam.is_inside_tree():
		return chest + CombatExt.forward(p._yaw) * reach
	var from := cam.global_position
	var dir := -cam.global_basis.z
	var to := from + dir * (reach + 8.0)
	var q := PhysicsRayQueryParameters3D.create(from, to, MASK_SHOT)
	q.exclude = [p.get_rid()]
	var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
	var pt: Vector3 = hit.position if not hit.is_empty() else to
	if (pt - chest).dot(dir) < 1.5:
		pt = chest + dir * reach
	return pt


func _camera(p: Player, delta: float, gun: String) -> void:
	if p.camera == null or p.spring == null or p.seat_vehicle != null:
		return
	var k := smoothstep(0.0, 1.0, _aim_k)
	_cam_kick *= exp(-delta * 9.0)
	if absf(_cam_kick) < 0.0004:
		_cam_kick = 0.0
	if k <= 0.001 and _cam_kick == 0.0:
		if _cam_on:
			p.spring.position = Vector3.ZERO
			_cam_on = false
		_last_yaw = p._yaw
		return
	_cam_on = true
	var scoped := bool(GunDefs.stats(gun).get("scope", false))
	if not p.first_person and p.state == "walk":
		p.spring.position = Vector3(0.62, 0.06, 0.0) * k
		p.spring.spring_length = lerpf(4.2, 1.15 if scoped else 1.65, k)
	var fov_aim := 17.0 if scoped else Settings.fov * 0.74
	p.camera.fov = lerpf(Settings.fov, fov_aim, k)
	if p.cam_pitch:
		p.cam_pitch.rotation.x = p._pitch + _cam_kick
	# a slower mouse while zoomed in, so the scope does not swing about
	var slow := lerpf(1.0, clampf(p.camera.fov / Settings.fov * 1.3, 0.3, 1.0), k)
	if slow < 0.99:
		p._yaw = _last_yaw + angle_difference(_last_yaw, p._yaw) * slow
	_last_yaw = p._yaw


func _hud(p: Player, gun: String, s: Dictionary) -> void:
	hud.show_gun(not hide_hud)
	hud.gun = gun
	hud.aim = _aim_k
	hud.spread = lerpf(float(s.spread), float(s.aim_spread), _aim_k)
	hud.bloom = _bloom
	hud.mag = int(s.mag)
	hud.loaded = shown_loaded(gun)
	hud.stock = GunDefs.stock(String(s.ammo)) if not CombatExt.on_loan(Net.my_id(), gun) else hud.loaded + GunRange.TRY_ROUNDS
	hud.hit_t = _hit_t
	hud.scope = smoothstep(0.75, 1.0, _aim_k) if bool(s.get("scope", false)) and not p.first_person else 0.0
	hud.reload_k = clampf((_now() - _reload_start) / maxf(_reload_len, 0.01), 0.0, 1.0) if _reload_gun != "" else -1.0
	if hud.loaded <= 0 and hud.stock <= 0:
		hud.note = "No %s - Bonk & Bramble" % GunDefs.label(String(s.ammo)).to_lower()
	elif hud.loaded <= 0 and _reload_gun == "":
		hud.note = "R: reload"
	else:
		hud.note = ""
	hud.redraw()


## Rounds in my gun as I see them: the host's count minus my shots it has not answered yet.
func shown_loaded(gun: String) -> int:
	var n := int(_mag.get(gun, 0))
	for e: Array in _pending:
		if String(e[1]) == gun:
			n -= 1
	return maxi(0, n)


func _send_aim(now: float, force: bool = false) -> void:
	if not Net.is_online():
		return
	var changed: bool = _aiming != bool(_sent[0])
	var moved: bool = _aiming and absf(_pitch - float(_sent[1])) > 0.04 and now - float(_sent[2]) > 0.08
	var keep: bool = _aiming and now - float(_sent[2]) > 1.0
	if not (changed or moved or keep or force):
		return
	_sent = [_aiming, _pitch, now]
	for id in Net.targets():
		aim_state.rpc_id(id, _aiming, snappedf(_pitch, 0.01))


## Owner -> everyone: am I aiming, and how high (only how the arms look).
@rpc("any_peer", "call_remote", "unreliable_ordered")
func aim_state(on: Variant, pitch: Variant) -> void:
	if typeof(on) != TYPE_BOOL or (typeof(pitch) != TYPE_FLOAT and typeof(pitch) != TYPE_INT):
		return
	var o := Game._player_node(multiplayer.get_remote_sender_id()) as Player
	var pose := pose_of(o)
	if pose and is_finite(float(pitch)):
		pose.aiming = on
		pose.pitch = clampf(float(pitch), -1.2, 1.2)


# ======================================================================== firing (the shooter's PC)
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("throw"):
		return
	var p := _local()
	if p == null or p.is_bot or p.ui_blocked() or gun_shown(p) == "":
		return
	try_fire()
	get_viewport().set_input_as_handled()


## Fire the gun in my hand. Returns true when a shot went off.
func try_fire() -> bool:
	var p := _local()
	var gun := gun_shown(p)
	if gun == "" or p.state != "walk":
		return false
	var now := _now()
	if now < _next_shot:
		if _next_shot - now < 0.2:
			_queued = true
		return false
	var s := GunDefs.stats(gun)
	if safe_spot(p.global_position):
		if now > _toast_t:
			_toast_t = now + 3.0
			Events.toast.emit("Bramble's rule: no shooting indoors.")
		return false
	if _reload_gun != "":
		if bool(s.per_round) and _reload_gun == gun:
			# a tube gun stops loading to shoot: what went in so far stays in
			var got := GunDefs.rounds_after(gun, now - _reload_start, _reload_n)
			_mag[gun] = int(_mag.get(gun, 0)) + got
			_reload_gun = ""
			var pose0 := pose_of(p)
			if pose0:
				pose0.stop_reload()
		else:
			return false
	if shown_loaded(gun) <= 0:
		_next_shot = now + 0.35
		audio.play("empty", muzzle_of(p))
		try_reload()
		return false
	_next_shot = now + float(s.cd)
	_seq += 1
	var seq := _seq
	var muzzle := muzzle_of(p)
	var target := _aim_point(p, float(s.range))
	var dir := (target - muzzle).normalized()
	if dir.length() < 0.5:
		dir = CombatExt.forward(p._yaw)
	var spread := lerpf(float(s.spread), float(s.aim_spread), smoothstep(0.0, 1.0, _aim_k))
	var r: Dictionary
	if String(s.kind) == "arc":
		dir = _arc_launch(dir, muzzle.distance_to(target), float(s.speed))
		r = _trace_arc(p, gun, muzzle, dir)
	else:
		r = _trace_hitscan(p, gun, muzzle, dir, spread, seq)
	_pending.append([seq, gun])
	if _pending.size() > 24:
		_pending.pop_front()
	_bloom = 1.0
	_cam_kick += float(s.kick) * (1.6 if _aim_k > 0.5 else 1.0)
	if int(r.tkind) != 0:
		_hit_t = 0.25
	_show(p, gun, seq, muzzle, dir, spread, r.end, r.normal, int(r.surf), r.ends)
	if int(s.pellets) > 1 or gun == "g_scoped" or gun == "g_revolver":
		p.shake(0.03 if gun != "g_scoped" else 0.02)
	var gi := GunDefs.index_of(gun)
	if multiplayer.is_server():
		_host_fire(Net.my_id(), seq, gi, muzzle, dir, r.end, int(r.surf), int(r.tkind), int(r.tid), r.tpoint, int(r.npel))
	else:
		req_fire.rpc_id(1, seq, gi, muzzle, dir, r.end, int(r.surf), int(r.tkind), int(r.tid), r.tpoint, int(r.npel))
	return true


## Aim a slow shot a little upward so it comes down near the crosshair point.
func _arc_launch(dir: Vector3, dist: float, speed: float) -> Vector3:
	var t := clampf(dist, 2.0, 60.0) / maxf(speed, 1.0)
	var v := dir * speed + Vector3(0, 0.5 * 9.8 * t, 0)
	return v.normalized()


## Bullets and pellets: where each one stops, and what it hit. Returns a summary for the host.
func _trace_hitscan(p: Player, gun: String, muzzle: Vector3, dir: Vector3, spread: float, seq: int) -> Dictionary:
	var s := GunDefs.stats(gun)
	var reach := float(s.range)
	var n := int(s.pellets)
	var space := p.get_world_3d().direct_space_state
	var ends: Array = []
	var best := {"end": muzzle + dir * reach, "normal": -dir, "surf": GunFx.SURF_NONE, "tkind": 0, "tid": 0, "tpoint": Vector3.ZERO, "npel": 0, "ends": ends}
	var counts := {}
	var first := {}
	for k in n:
		var d := GunDefs.spread_dir(dir, spread, seq, k)
		var h := _ray(space, p, muzzle, d, reach)
		ends.append([h.end, h.normal, h.surf])
		if k == 0:
			best.end = h.end
			best.normal = h.normal
			best.surf = h.surf
		if int(h.tkind) != 0:
			var key := "%d:%d" % [h.tkind, h.tid]
			counts[key] = int(counts.get(key, 0)) + 1
			if not first.has(key):
				first[key] = h
	var top := ""
	for key: String in counts:
		if top == "" or int(counts[key]) > int(counts[top]):
			top = key
	if top != "":
		var h0: Dictionary = first[top]
		best.tkind = h0.tkind
		best.tid = h0.tid
		best.tpoint = h0.end
		best.npel = counts[top]
		if n == 1:
			best.end = h0.end
	return best


## One ray: the world (and other players' bodies) by physics, the bear and the range targets by shape.
func _ray(space: PhysicsDirectSpaceState3D, p: Player, from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var to := from + dir * reach
	var q := PhysicsRayQueryParameters3D.create(from, to, MASK_SHOT)
	q.exclude = [p.get_rid()]
	var hit := space.intersect_ray(q)
	var out := {"end": to, "normal": -dir, "surf": GunFx.SURF_NONE, "tkind": 0, "tid": 0}
	var dist := reach
	if not hit.is_empty():
		dist = from.distance_to(hit.position)
		out.end = hit.position
		out.normal = hit.normal
		var col: Object = hit.collider
		if col is Player and (col as Player) != p:
			out.surf = GunFx.SURF_SOFT
			out.tkind = 1
			out.tid = (col as Player).peer_id
		else:
			out.surf = _surface(col, hit.position, hit.normal)
	# the bear: a fat upright capsule
	var bear := get_parent().get_node_or_null("CombatBear") as Node3D
	if bear and bear.visible and String(bear.get("st")) not in ["away"]:
		var bd := _capsule_hit(from, dir, bear.global_position + Vector3(0, 0.55, 0), bear.global_position + Vector3(0, 1.45, 0), 0.75)
		if bd >= 0.0 and bd < dist:
			dist = bd
			out.end = from + dir * bd
			out.normal = -dir
			out.surf = GunFx.SURF_SOFT
			out.tkind = 2
			out.tid = 0
	# the range: targets, bottles, cans
	var rg := get_parent().get_node_or_null("GunRange")
	if rg:
		var th: Array = rg.ray_hit(from, dir, dist)
		if not th.is_empty():
			dist = float(th[0])
			out.end = from + dir * dist
			out.normal = -dir
			out.surf = int(th[2])
			out.tkind = 3
			out.tid = int(th[1])
	# --- hunt seat --- game animals and predators in their areas (scripts/ext/hunt/hunt_game.gd)
	if HuntExt.ON:
		var hh := HuntExt.ray_hit(from, dir, dist)
		if not hh.is_empty():
			dist = float(hh[0])
			out.end = from + dir * dist
			out.normal = -dir
			out.surf = GunFx.SURF_SOFT
			out.tkind = 4
			out.tid = int(hh[1])
	return out


## Distance along the ray to a capsule (segment a-b, radius r), or -1.
static func _capsule_hit(from: Vector3, dir: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	# closest approach of the ray to the segment, then the entry point of a sphere there
	var ab := b - a
	var best := -1.0
	for i in 5:
		var c := a + ab * (float(i) / 4.0)
		var t := (c - from).dot(dir)
		if t < 0.0:
			continue
		var d2 := (from + dir * t).distance_squared_to(c)
		if d2 <= r * r:
			var enter := t - sqrt(r * r - d2)
			if best < 0.0 or enter < best:
				best = maxf(enter, 0.0)
	return best


## What a bullet hit, for the right puff: snow on the ground, sparks on cars and metal, chips on wood.
func _surface(col: Object, at: Vector3, normal: Vector3) -> int:
	if col is VehicleBody3D or col is RigidBody3D or (col is Node and ((col as Node).is_in_group("vehicles") or (col as Node).is_in_group("traffic"))):
		return GunFx.SURF_METAL
	if normal.y > 0.75 and absf(at.y - MapBuilder.height(at.x, at.z)) < 0.6:
		return GunFx.SURF_SNOW
	if col is Node and String((col as Node).name).to_lower().contains("sign"):
		return GunFx.SURF_METAL
	return GunFx.SURF_WOOD


## Flare, potato, firework: step along the arc until it hits something.
func _trace_arc(p: Player, gun: String, muzzle: Vector3, dir: Vector3) -> Dictionary:
	var s := GunDefs.stats(gun)
	var vel := dir * float(s.speed)
	var space := p.get_world_3d().direct_space_state
	var t := 0.0
	var prev := muzzle
	var out := {"end": muzzle + dir * 5.0, "normal": Vector3.UP, "surf": GunFx.SURF_SNOW, "tkind": 0, "tid": 0, "tpoint": Vector3.ZERO, "npel": 0, "ends": []}
	var limit := float(s.range) * 1.6 / float(s.speed) + 1.0
	while t < limit:
		t += 0.04
		var cur := GunFx.arc_at(muzzle, vel, t)
		var seg := cur - prev
		var len := seg.length()
		if len > 0.001:
			var h := _ray(space, p, prev, seg / len, len)
			if (h.end as Vector3).distance_to(prev) < len - 0.001 or int(h.tkind) != 0:
				out.end = h.end
				out.normal = h.normal
				out.surf = h.surf
				out.tkind = h.tkind
				out.tid = h.tid
				out.tpoint = h.end
				out.npel = 1
				return out
		if muzzle.distance_to(cur) > float(s.range):
			out.end = cur
			return out
		prev = cur
	out.end = prev
	return out


## Seconds a slow shot from `from` takes to reach `end` (same sum on every PC).
static func arc_time(from: Vector3, dir: Vector3, speed: float, end: Vector3) -> float:
	var h := Vector2(end.x - from.x, end.z - from.z).length()
	var hv := Vector2(dir.x, dir.z).length() * speed
	if hv < 0.5:
		return clampf(absf(end.y - from.y) / maxf(speed, 1.0), 0.05, 4.0)
	return clampf(h / hv, 0.05, 4.0)


# ======================================================================== showing a shot (every PC)
## Flash, sound, kick, tracer(s), the impact and the scared townsfolk. ends = per-pellet [end, normal, surf]
## (the shooter's own PC knows them; other PCs work them out from the same spread).
func _show(o: Player, gun: String, seq: int, muzzle: Vector3, dir: Vector3, spread: float, end: Vector3, normal: Vector3, surf: int, ends: Array) -> void:
	var s := GunDefs.stats(gun)
	if s.is_empty():
		return
	var pose := pose_of(o)
	if pose:
		pose.kick()
	var big := int(s.pellets) > 1 or gun in ["g_scoped", "g_revolver"]
	var tint := Color("#ff7a5a") if gun == "g_flare" else Color("#ffcf7a")
	fx.flash(muzzle, dir, big, tint)
	audio.play(gun, muzzle)
	_mechanics(o, gun)
	if String(s.kind) == "arc":
		var vel := dir * float(s.speed)
		var t := arc_time(muzzle, dir, float(s.speed), end)
		var land := func(at: Vector3) -> void: _arc_landed(gun, at, surf)
		fx.arc(gun, muzzle, vel, t, land)
		return
	if ends.is_empty():
		# another PC: the same pellets from the same seed, as far as the main one went
		var dist := muzzle.distance_to(end)
		for k in int(s.pellets):
			var d := GunDefs.spread_dir(dir, spread, seq, k) if int(s.pellets) > 1 else (end - muzzle).normalized()
			ends.append([muzzle + d * dist if k > 0 else end, normal if k == 0 else -d, surf])
	for k in ends.size():
		var e: Array = ends[k]
		if k < 3:
			fx.tracer(muzzle + dir * 0.1, e[0])
		if int(e[2]) != GunFx.SURF_NONE:
			fx.impact(e[0], e[1], int(e[2]))
	if surf == GunFx.SURF_METAL:
		audio.play("ping" if seq % 2 == 0 else "ping2", end)
	_scare(muzzle, end)


## The lever, pump or bolt worked after a shot, with its sound and a spent case flying out.
func _mechanics(o: Player, gun: String) -> void:
	var m := model_of(o)
	var right := o.global_basis.x if o else Vector3.RIGHT
	var at := muzzle_of(o)
	if m:
		var ej := GunModels.marker(m, "Eject")
		if ej and ej.is_inside_tree():
			at = ej.global_position
	match gun:
		"g_pistol":
			fx.shell(at, -right)
		"g_lever", "g_pump", "g_scoped":
			var snd := {"g_lever": "cyc_lever", "g_pump": "cyc_pump", "g_scoped": "cyc_bolt"}[gun] as String
			var delay := 0.16 if gun != "g_scoped" else 0.3
			get_tree().create_timer(delay).timeout.connect(func() -> void:
				if not is_instance_valid(o):
					return
				audio.play(snd, o.global_position + Vector3(0, 1.3, 0))
				var where := at
				var mm := model_of(o)
				if mm:
					var ej2 := GunModels.marker(mm, "Eject")
					if ej2 and ej2.is_inside_tree():
						where = ej2.global_position
				fx.shell(where, -o.global_basis.x, gun == "g_pump"))


func _arc_landed(gun: String, at: Vector3, surf: int) -> void:
	var w := get_parent()
	match gun:
		"g_rocket":
			for c: Color in [Color("#ff5a4a"), Color("#ffd23f"), Color("#7fd0ff"), Color("#9fe39a")]:
				Burst.spawn(w, at + Vector3(0, 0.6, 0), c, 14, 6.0, 0.13, 1.1, -3.0, 4.0)
			SoundDirector.at("firework", at, -4.0, 1.2)
		"g_spud":
			Burst.spawn(w, at, Color("#b08850"), 10, 3.0, 0.08, 0.6, -9.0, 0.0)
			audio.play("thock", at)
		"g_flare":
			Burst.spawn(w, at, Color("#ff7a5a"), 10, 2.5, 0.07, 0.8, -4.0, 3.0)
	fx.impact(at, Vector3.UP, surf if surf != GunFx.SURF_NONE else GunFx.SURF_SNOW)
	_scare(at + Vector3(0, 0.5, 0), at)


var _scare_t := 0.0


## Townsfolk near the shot (or along its path) flinch, duck and hurry a few steps away; farm animals
## jump. Nobody can be hurt. Every PC does this for itself (the townsfolk are the same everywhere).
func _scare(from: Vector3, at: Vector3) -> void:
	var now := _now()
	if now - _scare_t < 0.12:
		return
	_scare_t = now
	for n in get_tree().get_nodes_in_group("interactable"):
		var t := n as Townsfolk
		if t == null or not t.visible:
			continue
		var q := t.global_position + Vector3(0, 1.0, 0)
		if q.distance_squared_to(at) < 81.0 or _seg_dist(from, at, q) < 3.5:
			_flinch(t, from, now)
	var w := get_parent()
	if w and "animal_nodes" in w:
		for a in (w.animal_nodes as Dictionary).values():
			var an := a as Animal
			if an and (an.global_position.distance_squared_to(at) < 100.0 or _seg_dist(from, at, an.global_position) < 4.0):
				_hop(an, now)


static func _seg_dist(a: Vector3, b: Vector3, q: Vector3) -> float:
	var ab := b - a
	var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return q.distance_to(a + ab * t)


func _flinch(t: Townsfolk, from: Vector3, now: float) -> void:
	if float(t.get_meta("gun_flinch", 0.0)) > now:
		return
	t.set_meta("gun_flinch", now + 3.0)
	if t.rig:
		t.rig.set_expression("open", 1.8)
		t.rig.play_emote("pick")      # ducks down
	var away := t.global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
	var goal := t.position + away * 4.5
	goal.x = clampf(goal.x, t.area.position.x, t.area.end.x)
	goal.z = clampf(goal.z, t.area.position.y, t.area.end.y)
	t._leg_from = t.position
	t.target = Vector3(goal.x, t.position.y, goal.z)
	t._leg_len = maxf(0.1, Vector2(goal.x - t.position.x, goal.z - t.position.z).length())
	t.idle_t = 0.45
	var sp := t.speed
	t.speed = 3.6
	get_tree().create_timer(2.2).timeout.connect(func() -> void:
		if is_instance_valid(t):
			t.speed = sp)


func _hop(a: Animal, now: float) -> void:
	if float(a.get_meta("gun_hop", 0.0)) > now or a.visual == null:
		return
	a.set_meta("gun_hop", now + 2.0)
	var v := a.visual
	var y0 := v.position.y
	var tw := v.create_tween()
	tw.tween_property(v, "position:y", y0 + 0.35, 0.14).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(v, "position:y", y0, 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	SoundDirector.at(a.type, a.global_position + Vector3(0, 0.6, 0), 2.0, 1.15)


# ======================================================================== reloading
## R (or an empty gun): fill it up from the ranch storage.
func try_reload() -> void:
	var p := _local()
	var gun := gun_shown(p)
	if gun == "" or _reload_gun != "" or p.state != "walk":
		return
	var s := GunDefs.stats(gun)
	var loaded := shown_loaded(gun)
	var free := GunRange.TRY_ROUNDS if CombatExt.on_loan(Net.my_id(), gun) else GunDefs.stock(String(s.ammo)) - loaded
	var plan := GunDefs.reload_plan(gun, loaded, free)
	if int(plan[1]) <= 0:
		if loaded < int(s.mag) and _now() > _toast_t:
			_toast_t = _now() + 2.5
			Events.toast.emit("No %s left - buy a box at %s." % [GunDefs.label(String(s.ammo)).to_lower(), CombatGear.SHOP_NAME])
		return
	_reload_gun = gun
	_reload_start = _now()
	_reload_len = float(plan[0])
	_reload_n = int(plan[1])
	_show_reload(p, gun, _reload_len, _reload_n)
	var gi := GunDefs.index_of(gun)
	if multiplayer.is_server():
		_host_reload(Net.my_id(), gi)
	else:
		req_reload.rpc_id(1, gi)


func _show_reload(o: Player, gun: String, secs: float, n: int) -> void:
	var s := GunDefs.stats(gun)
	var pose := pose_of(o)
	if pose:
		pose.start_reload(secs, n if bool(s.per_round) else 1)
	var times: Array = []
	match gun:
		"g_pistol":
			times = [[0.25 * secs, "rl_mag"]]
		"g_revolver":
			times = [[0.05, "rl_cyl"], [secs * 0.45, "rl_shell"], [secs * 0.6, "rl_shell"]]
		"g_lever", "g_pump":
			for i in n:
				times.append([(float(i) + 0.6) * float(s.reload), "rl_shell"])
			if gun == "g_pump":
				times.append([secs - 0.15, "cyc_pump"])
		"g_double":
			times = [[0.05, "rl_break"], [secs * 0.45, "rl_shell"], [secs * 0.6, "rl_shell"], [secs - 0.3, "rl_break"]]
		"g_scoped":
			times = [[0.1, "cyc_bolt"], [secs * 0.55, "rl_mag"]]
		_:
			times = [[0.1, "rl_break"], [secs * 0.55, "rl_shell"]]
	for e: Array in times:
		get_tree().create_timer(maxf(0.01, float(e[0]))).timeout.connect(func() -> void:
			if is_instance_valid(o) and gun_shown(o) == gun:
				audio.play(String(e[1]), o.global_position + Vector3(0, 1.2, 0)))
	if gun == "g_double" or gun == "g_revolver":
		# the spent cases drop out when it opens
		get_tree().create_timer(0.25).timeout.connect(func() -> void:
			if is_instance_valid(o) and gun_shown(o) == gun:
				for i in (2 if gun == "g_double" else 3):
					fx.shell(muzzle_of(o) - o.global_basis.z * -0.4 + Vector3(0, -0.1, 0), -o.global_basis.x * 0.3, gun == "g_double"))


# ======================================================================== the host
@rpc("any_peer", "call_remote", "reliable")
func req_fire(seq: Variant, gi: Variant, muzzle: Variant, dir: Variant, end: Variant, surf: Variant, tkind: Variant, tid: Variant, tpoint: Variant, npel: Variant) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not Net.players.has(sender) or not _flood_ok(sender):
		return
	for v: Variant in [seq, gi, surf, tkind, tid, npel]:
		if typeof(v) != TYPE_INT:
			return
	for v: Variant in [muzzle, dir, end, tpoint]:
		if typeof(v) != TYPE_VECTOR3 or not (v as Vector3).is_finite():
			return
	_host_fire(sender, seq, gi, muzzle, dir, end, surf, tkind, tid, tpoint, npel)


@rpc("any_peer", "call_remote", "reliable")
func req_reload(gi: Variant) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not Net.players.has(sender) or typeof(gi) != TYPE_INT or not _flood_ok(sender):
		return
	_host_reload(sender, gi)


func _flood_ok(peer: int) -> bool:
	var ms := Time.get_ticks_msec()
	var r: Array = _h_flood.get(peer, [ms, 0])
	if ms - int(r[0]) > 1000:
		r = [ms, 0]
	r[1] = int(r[1]) + 1
	_h_flood[peer] = r
	return int(r[1]) <= 12


func _loaded(peer: int, gun: String) -> int:
	return int((_h_mag.get(peer, {}) as Dictionary).get(gun, 0))


func _set_loaded(peer: int, gun: String, n: int) -> void:
	if not _h_mag.has(peer):
		_h_mag[peer] = {}
	(_h_mag[peer] as Dictionary)[gun] = n


## Rounds of this ammo in the storage that are not loaded in anybody's gun.
func _free_rounds(ammo: String) -> int:
	var n := GunDefs.stock(ammo)
	for peer in _h_mag:
		var d: Dictionary = _h_mag[peer]
		for g: String in d:
			if String(GunDefs.stats(g).get("ammo", "")) == ammo:
				n -= int(d[g])
	return maxi(0, n)


## Host: check a shot from `peer` and decide what it did.
func _host_fire(peer: int, seq: int, gi: int, muzzle: Vector3, dir: Vector3, end: Vector3, surf: int, tkind: int, tid: int, tpoint: Vector3, npel: int) -> void:
	var gun := GunDefs.id_at(gi)
	var shooter := Game._player_node(peer) as Player
	var now := _now()
	var why := ""
	var loan := CombatExt.on_loan(peer, gun)
	if gun == "" or CombatExt.held_by(peer) != gun or not (GunDefs.owned(gun) or loan):
		why = "gun"
	elif shooter == null or shooter.state != "walk" or shooter.seat_vehicle != null:
		why = "state"
	elif not GunDefs.muzzle_ok(muzzle, shooter.global_position, shooter.velocity.length() if shooter.is_local else 6.0):
		why = "muzzle"
	elif absf(dir.length() - 1.0) > 0.02:
		why = "dir"
	elif not GunDefs.rate_ok(gun, now - float(_h_last.get(peer, -100.0))):
		why = "rate"
	elif safe_spot(shooter.global_position):
		why = "indoors"
	var s := GunDefs.stats(gun)
	if why == "" and _h_reload.has(peer):
		var rl: Array = _h_reload[peer]
		if String(rl[0]) == gun and bool(s.per_round):
			_set_loaded(peer, gun, _loaded(peer, gun) + GunDefs.rounds_after(gun, now - float(rl[1]), int(rl[2])))
			_h_reload.erase(peer)
		else:
			why = "reloading"
	var ammo := String(s.get("ammo", ""))
	if why == "" and (_loaded(peer, gun) <= 0 or (GunDefs.stock(ammo) <= 0 and not loan)):
		why = "empty"
	if why != "":
		stats_refused += 1
		print("[guns] host refused a shot from %d: %s" % [peer, why])
		if gun != "":
			_tell_ammo(peer, gun, seq)
		return
	stats_shots += 1
	_h_last[peer] = now
	_set_loaded(peer, gun, _loaded(peer, gun) - 1)
	if not loan:
		Game.inventory[ammo] = GunDefs.stock(ammo) - 1
		Game._mark("econ")
	# the hit point must be on the aimed line, in range; else it flew off into the distance
	if not GunDefs.on_line(gun, muzzle, dir, end):
		end = muzzle + dir * minf(float(s.range), 40.0)
		surf = GunFx.SURF_NONE
		tkind = 0
	if tkind != 0 and not (GunDefs.on_line(gun, muzzle, dir, tpoint) and _clear_line(muzzle, tpoint)):
		tkind = 0
	_tell_ammo(peer, gun, seq)
	if HuntExt.ON:   # --- hunt seat --- deer in earshot run, predators close by back off
		HuntExt.host_fired(peer, gun, muzzle, end)
	for id in Net.targets():
		if id != peer:
			fx_shot.rpc_id(id, peer, seq, gi, muzzle, dir, end, surf)
	if peer != Net.my_id() and shooter:
		stats_seen += 1
		_show(shooter, gun, seq, muzzle, dir, float(s.spread), end, -dir, surf, [])
	if tkind == 0:
		return
	if String(s.kind) == "arc":
		var t := arc_time(muzzle, dir, float(s.speed), end)
		_h_later.append([now + t, _apply_hit.bind(peer, gun, muzzle, dir, tkind, tid, tpoint, npel)])
		wake()
	else:
		_apply_hit(peer, gun, muzzle, dir, tkind, tid, tpoint, npel)


## Host: nothing solid of the world between the muzzle and the target point.
func _clear_line(from: Vector3, to: Vector3) -> bool:
	var w3 := get_parent() as Node3D
	if w3 == null or not w3.is_inside_tree():
		return true
	var space: PhysicsDirectSpaceState3D = w3.get_world_3d().direct_space_state
	if space == null:
		return true
	var d := from.distance_to(to)
	if d < 0.6:
		return true
	var q := PhysicsRayQueryParameters3D.create(from, from + (to - from).normalized() * (d - 0.5), 1)
	return space.intersect_ray(q).is_empty()


## Host: what a checked hit does.
func _apply_hit(peer: int, gun: String, muzzle: Vector3, dir: Vector3, tkind: int, tid: int, tpoint: Vector3, npel: int) -> void:
	var s := GunDefs.stats(gun)
	var shooter := Game._player_node(peer) as Player
	match tkind:
		1:
			var vic := Game._player_node(tid) as Player
			if vic == null or tid == peer or not Net.players.has(tid):
				return
			if not GunDefs.target_near("player", vic.global_position, tpoint, 4.0):
				print("[guns] host: %d claimed a hit on %d but they were not there" % [peer, tid])
				return
			_knock(peer, vic, GunDefs.push_for(gun, dir, npel), shooter)
		2:
			var bear := get_parent().get_node_or_null("CombatBear")
			if bear == null or not GunDefs.target_near("bear", bear.global_position + Vector3(0, 1.0, 0), tpoint, 5.0):
				return
			var dmg := GunDefs.bear_damage(gun, muzzle.distance_to(tpoint), npel)
			bear.host_shot(shooter, dmg, float(s.get("scare", 0.0)))
		3:
			var rg := get_parent().get_node_or_null("GunRange")
			if rg:
				rg.host_hit(peer, tid, tpoint)
		4:
			if HuntExt.ON:   # --- hunt seat --- a deer, a wolf, a wild dog
				HuntExt.host_hit(peer, gun, tid, tpoint)
	# the firework pops: friends close to where it burst tumble too
	if float(s.get("blast", 0.0)) > 0.0:
		for n in get_tree().get_nodes_in_group("players"):
			var o := n as Player
			if o and o.peer_id != peer and o.peer_id != tid and Net.players.has(o.peer_id) and o.global_position.distance_to(tpoint) < float(s.blast):
				_knock(peer, o, GunDefs.push_for(gun, o.global_position - tpoint + Vector3(0, 0.5, 0)), shooter)


func _knock(peer: int, vic: Player, push: Vector3, shooter: Player) -> void:
	if not CombatExt.pvp:
		return
	if safe_spot(vic.global_position) or (shooter and safe_spot(shooter.global_position)):
		return
	var cn := CombatExt.net(get_tree())
	if cn:
		cn.host_shot_knock(peer, vic, push)


## Host: an arc lands, a reload finishes, a loaner who left the range gives the gun back.
func _host_tick() -> void:
	if not multiplayer.is_server():
		return
	if not CombatExt.loans.is_empty():
		_loan_t -= get_process_delta_time()
		if _loan_t <= 0.0:
			_loan_t = 1.0
			for k: String in CombatExt.loans.keys():
				var o := Game._player_node(int(k))
				if o == null or not GunRange.on_range(o.global_position) or CombatExt.held_by(int(k)) != String(CombatExt.loans[k]):
					if CombatExt.held_by(int(k)) == String(CombatExt.loans[k]):
						CombatExt.held.erase(k)
					CombatExt.loans.erase(k)
					_h_mag.erase(int(k))
					Game.ext_sync("combat")
					if o:
						Game._toast_to(int(k), "Bramble takes the loaner back - buy your own at the shop.")
	if _h_reload.is_empty() and _h_later.is_empty():
		return
	var now := _now()
	for i in range(_h_later.size() - 1, -1, -1):
		if now >= float(_h_later[i][0]):
			var cb: Callable = _h_later[i][1]
			_h_later.remove_at(i)
			cb.call()
	for peer in _h_reload.keys():
		var r: Array = _h_reload[peer]
		if now >= float(r[1]) + float(r[3]):
			_h_reload.erase(peer)
			var gun := String(r[0])
			var room := int(GunDefs.stats(gun).mag) - _loaded(peer, gun)
			var free := GunRange.TRY_ROUNDS if CombatExt.on_loan(peer, gun) else _free_rounds(String(GunDefs.stats(gun).ammo))
			var add := mini(mini(int(r[2]), room), free)
			_set_loaded(peer, gun, _loaded(peer, gun) + maxi(0, add))
			_tell_ammo(peer, gun, -1)


func _host_reload(peer: int, gi: int) -> void:
	var gun := GunDefs.id_at(gi)
	var loan := CombatExt.on_loan(peer, gun)
	if gun == "" or CombatExt.held_by(peer) != gun or not (GunDefs.owned(gun) or loan) or _h_reload.has(peer):
		return
	var s := GunDefs.stats(gun)
	var plan := GunDefs.reload_plan(gun, _loaded(peer, gun), GunRange.TRY_ROUNDS if loan else _free_rounds(String(s.ammo)))
	if int(plan[1]) <= 0:
		_tell_ammo(peer, gun, -2)
		return
	_h_reload[peer] = [gun, _now(), int(plan[1]), float(plan[0])]
	wake()
	for id in Net.targets():
		if id != peer:
			fx_reload.rpc_id(id, peer, gi, float(plan[0]), int(plan[1]))
	if peer != Net.my_id():
		var o := Game._player_node(peer) as Player
		if o:
			_show_reload(o, gun, float(plan[0]), int(plan[1]))


func _tell_ammo(peer: int, gun: String, ack: int) -> void:
	var gi := GunDefs.index_of(gun)
	if peer == Net.my_id():
		gun_ammo(gi, _loaded(peer, gun), ack)
	elif Net.players.has(peer):
		gun_ammo.rpc_id(peer, gi, _loaded(peer, gun), ack)


## Host -> the shooter: rounds loaded in this gun now. ack = the last shot the host answered;
## -1 = a reload finished, -2 = nothing to reload with.
@rpc("authority", "call_remote", "reliable")
func gun_ammo(gi: int, loaded: int, ack: int) -> void:
	var gun := GunDefs.id_at(gi)
	if gun == "":
		return
	_mag[gun] = clampi(loaded, 0, int(GunDefs.stats(gun).mag))
	if ack >= 0:
		for i in range(_pending.size() - 1, -1, -1):
			if int(_pending[i][0]) <= ack and String(_pending[i][1]) == gun:
				_pending.remove_at(i)
	elif ack == -1 and _reload_gun == gun:
		_reload_gun = ""
	elif ack == -2 and _reload_gun == gun:
		_reload_gun = ""
		var pose := pose_of(_local())
		if pose:
			pose.stop_reload()
		Events.toast.emit("No %s left - buy a box at %s." % [GunDefs.label(String(GunDefs.stats(gun).ammo)).to_lower(), CombatGear.SHOP_NAME])


## Host -> everyone but the shooter: a shot went off (where from, which way, where it landed).
@rpc("authority", "call_remote", "unreliable")
func fx_shot(peer: int, seq: int, gi: int, muzzle: Vector3, dir: Vector3, end: Vector3, surf: int) -> void:
	var gun := GunDefs.id_at(gi)
	var o := Game._player_node(peer) as Player
	if gun == "" or o == null or not muzzle.is_finite() or not dir.is_finite() or not end.is_finite():
		return
	# start the tracer at the gun this PC shows (the friend's body is shown a moment late)
	var m := muzzle_of(o)
	if m.distance_to(muzzle) > 3.0:
		m = muzzle
	var s := GunDefs.stats(gun)
	stats_seen += 1
	_show(o, gun, seq, m, dir, float(s.spread), end, -dir, clampi(surf, 0, 5), [])


## Host -> everyone but the reloader: show the reload.
@rpc("authority", "call_remote", "reliable")
func fx_reload(peer: int, gi: int, secs: float, n: int) -> void:
	var gun := GunDefs.id_at(gi)
	var o := Game._player_node(peer) as Player
	if gun == "" or o == null or not is_finite(secs):
		return
	_show_reload(o, gun, clampf(secs, 0.2, 8.0), clampi(n, 1, 10))


# ======================================================================== safe places
## No shooting indoors: shops, the arcade, Bonk & Bramble itself, the ranch house.
static func safe_spot(pos: Vector3) -> bool:
	if StoreInteriors.room_of(pos) != "":
		return true
	if ArcadeHall.is_inside(pos):
		return true
	var sp: Vector3 = CombatExt.SHOP_POS
	if MapPlan.rehoused("outfitters"):   # --- rh2 seat --- in the shop's own numbers (floor 0) on its pad
		var q := MapPlan.to_today("outfitters", pos)
		if absf(q.x - sp.x) < CombatShop.D * 0.5 and absf(q.z - sp.z) < CombatShop.W * 0.5 and q.y < CombatShop.H:
			return true
	elif absf(pos.x - sp.x) < CombatShop.D * 0.5 and absf(pos.z - sp.z) < CombatShop.W * 0.5 and pos.y < MapBuilder.height(sp.x, sp.z) + CombatShop.H:
		return true
	if Rect2(-253, -39, 16, 12).has_point(Vector2(pos.x, pos.z)):
		return true
	return false
