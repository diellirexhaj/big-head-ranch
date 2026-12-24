class_name PoliceCar
extends AnimatableBody3D
## A Sheriff's patrol car. On the host it chases a wanted player: aims a little ahead of them,
## steers round walls and trees with three feelers, backs up when stuck. Everyone else follows
## the host's position updates. Red/blue light bar and a siren while chasing.

const MAX_SPEED := 22.0
const ACCEL := 10.0
const TURN := 2.1
const SIREN := "res://assets/audio/sfx/siren_wail.wav"
const MODEL_PATH := "res://assets/models/trucks/sheriff_cruiser.glb"
const WHEEL_R := 0.4
const CORNER_SPEED := 8.0        # through a sharp corner
const GRID_RANGE := 70.0         # nearer than this the way is planned on the town grid, further along the roads
const PoliceNav := preload("res://scripts/police_nav.gd")

static var debug := false
var id := 0
var target_peer := 0
var leaving := false
var leave_t := 0.0
var hold_t := 0.0                # after a stop: sits there with its lights going this long before driving off
var speed := 0.0
var yaw := 0.0
var vel := Vector3.ZERO
var stuck_total := 0.0
var reversals := 0       # times it had to back up (stats for the AI test)
var respawns := 0
var unstucks := 0
var _host := false
var _pitch := 0.0
var _reverse_t := 0.0
var _rev_steer := 1.0
var _stuck_t := 0.0
var _check_t := 1.0
var _check_pos := Vector3.ZERO
var _avoid := 0.0
var _tick := 0
var _net_pos := Vector3.ZERO
var _net_vel := Vector3.ZERO
var _net_yaw := 0.0
var _net_pitch := 0.0
var _net_age := -1.0
var _bar: Array[MeshInstance3D] = []
var _mats: Array[Material] = []
var _light: OmniLight3D
var _siren: AudioStreamPlayer3D
var _blink := 0.0
var _path := PackedVector3Array()
var _path_i := 0
var _repath_t := 0.0
var _direct := false
var _no_direct_t := 0.0
var _wheels: Array[Node3D] = []
var _wheel_front: Array[bool] = []
var _lamp_head: MeshInstance3D
var _lamp_tail: MeshInstance3D
var _head_mats: Array[Material] = []
var _night := -1
var _spin := 0.0
var _steer := 0.0
var _prev_yaw := 0.0
var target_rid := RID()          # the car we're chasing (feelers don't steer away from it)
var _last_hit: Object = null
var _ghosted: Array[PhysicsBody3D] = []
var _ghost_t := 0.0
var leave_goal := Vector3.INF    # a road spot well away that a car drives off to when it's done
var _anchor := Vector3.INF       # "still inside the same few metres?" for the long-term stuck timer
var _park_ref := -1.0            # stopped behind another cruiser / at the car we're after (distance then)
var _pass_body: Node3D = null    # slow traffic we're overtaking
var _pass_t := 0.0
var _pass_side := 1.0
var _bump_t := 0.0               # how long a traffic car / freight truck has been in our way


func build(host: bool) -> void:
	_host = host
	collision_layer = 4
	collision_mask = (1 | 4) if host else 0
	sync_to_physics = not host
	add_to_group("npc_cars")
	add_to_group("police")
	var bb := AABB(Vector3(-0.9, 0.2, -2.0), Vector3(1.8, 1.4, 4.0))
	var m := Props.load_model(MODEL_PATH, 1.0, 0.0)
	if m:
		_build_model(m)
		return
	m = Props.kenney("car-kit", "police", Vehicle.MODEL_SCALE, 0.0)
	if m:
		m.rotation.y = PI
		add_child(m)
		var first := true
		for mi in Toon._all_meshes(m):
			var mm := mi as MeshInstance3D
			if mm.mesh == null:
				continue
			var a := Vehicle._rel_xform(mm, self) * mm.mesh.get_aabb()
			bb = a if first else bb.merge(a)
			first = false
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var bottom := bb.position.y + 0.4
	box.size = Vector3(bb.size.x * 0.95, maxf(bb.end.y - bottom, 0.8), bb.size.z * 0.97)
	cs.shape = box
	cs.position = Vector3(bb.get_center().x, bottom + box.size.y * 0.5, bb.get_center().z)
	add_child(cs)
	# light bar: red left, blue right, swapping
	_mats = [Toon.mat(Color("#ff3b30"), 0.0, 4.0), Toon.mat(Color("#2f7bff"), 0.0, 4.0), Toon.mat(Color("#40363a"))]
	for k in 2:
		var lm := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.36, 0.16, 0.26)
		lm.mesh = bm
		lm.position = Vector3((-0.21 if k == 0 else 0.21), bb.end.y + 0.02, bb.get_center().z + 0.15)
		lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lm)
		_bar.append(lm)
	_build_common(bb)


## The Frost County Sheriff cruiser (Blender-scripted, art_src/scripts/trucks/build_trucks.py):
## green/white two-tone, gold star on the doors, push bar, red/blue light bar, wheels that turn.
func _build_model(m: Node3D) -> void:
	m.rotation.y = PI
	add_child(m)
	var bb := AABB()
	var first := true
	for mi in Toon._all_meshes(m):
		var mm := mi as MeshInstance3D
		if mm.mesh == null:
			continue
		var nm := String(mm.name)
		if nm.begins_with("wheel") or nm.begins_with("lamps") or nm.begins_with("lightbar"):
			mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if nm.begins_with("lightbar"):
			continue
		var a := Vehicle._rel_xform(mm, self) * mm.mesh.get_aabb()
		bb = a if first else bb.merge(a)
		first = false
	Props.set_vis_range(m, 320.0)
	var red: MeshInstance3D = null
	var blue: MeshInstance3D = null
	for c in m.get_children():
		var nm := String(c.name)
		if nm.begins_with("wheel"):
			_wheels.append(c)
			_wheel_front.append(nm.begins_with("wheel-front"))
		elif nm == "lightbar-red":
			red = c as MeshInstance3D
		elif nm == "lightbar-blue":
			blue = c as MeshInstance3D
		elif nm == "lamps-head":
			_lamp_head = c as MeshInstance3D
		elif nm == "lamps-tail":
			_lamp_tail = c as MeshInstance3D
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var bottom := bb.position.y + 0.4
	box.size = Vector3(1.9, maxf(bb.end.y - bottom, 0.8), bb.size.z * 0.97)
	cs.shape = box
	cs.position = Vector3(0.0, bottom + box.size.y * 0.5, bb.get_center().z)
	add_child(cs)
	_mats = [Toon.mat(Color("#ff3b30"), 0.0, 5.0), Toon.mat(Color("#2f7bff"), 0.0, 5.0),
		Toon.mat(Color("#8a2a26"), 0.0), Toon.mat(Color("#27407a"), 0.0)]
	if red and blue:
		_bar = [red, blue]
	_head_mats = [Toon.mat(Color("#f3ead0"), 0.0), Toon.mat(Color("#fff3c4"), 0.0, 3.0),
		Toon.mat(Color("#b8312c"), 0.0, 0.4), Toon.mat(Color("#ff3b30"), 0.0, 2.2)]
	_build_common(bb)


## Flashing glow + siren (both looks).
func _build_common(bb: AABB) -> void:
	_light = OmniLight3D.new()
	_light.omni_range = 11.0
	_light.light_energy = 2.5
	_light.shadow_enabled = false
	_light.position = Vector3(0, bb.end.y + 0.5, bb.get_center().z)
	add_child(_light)
	if DisplayServer.get_name() != "headless" and not Settings.cl_bot and ResourceLoader.exists(SIREN):
		_siren = AudioStreamPlayer3D.new()
		var st: AudioStream = load(SIREN)
		if st is AudioStreamWAV:
			var w := st as AudioStreamWAV
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(w.get_length() * w.mix_rate)
		_siren.stream = st
		_siren.bus = "SFX"
		_siren.unit_size = 10.0
		_siren.max_distance = 160.0
		_siren.volume_db = -12.0
		_siren.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		_siren.pitch_scale = randf_range(0.96, 1.04)
		add_child(_siren)
		_siren.play(randf() * 2.0)


## Back away from whatever is in front (the car it has just stopped), nose swinging to the
## open side, before driving on.
func back_off(space: PhysicsDirectSpaceState3D, secs: float) -> void:
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var origin := global_position + Vector3(0, 0.9, 0)
	var l := _ray(space, origin, fwd.rotated(Vector3.UP, 1.1), 12.0)
	var r := _ray(space, origin, fwd.rotated(Vector3.UP, -1.1), 12.0)
	_rev_steer = 1.0 if l > r else -1.0
	_reverse_t = secs


## Forget the current manoeuvre (after a respawn).
func reset_drive() -> void:
	stuck_total = 0.0
	_stuck_t = 0.0
	_reverse_t = 0.0
	speed = 0.0
	_repath_t = 0.0
	_path = PackedVector3Array()
	_path_i = 0
	_direct = false
	_anchor = Vector3.INF
	_park_ref = -1.0
	_pass_body = null
	_bump_t = 0.0
	_unghost()


var _cut_i := -1      # path point the corner-cutting test below was last done for
var _cut_tick := 0
var _cut_ok := true


## Does a car fit along the straight line from here to the path point after next? (looked at a
## few times a second, not every step)
func _may_cut(space: PhysicsDirectSpaceState3D, pos: Vector3, nxt: Vector3) -> bool:
	if _cut_i != _path_i or _tick - _cut_tick >= 8:
		_cut_i = _path_i
		_cut_tick = _tick
		_cut_ok = not PoliceNav.blocked_line(space, pos, nxt)
	return _cut_ok


func place_at(pos: Vector3, face_yaw: float) -> void:
	yaw = face_yaw
	_check_pos = pos
	global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	_net_pos = pos
	_net_yaw = yaw


static func yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


# ======================================================================== chasing (host)
## One frame of driving toward `target` (or away from it while `leaving`).
## Finding the way: straight at them when the view is clear and they're close; otherwise a path
## through the town grid (PoliceNav: round buildings, trees, fences) when they're within ~150 m,
## or along the road graph when they're further. Getting unstuck, in order: feelers steer round
## what's ahead; if the car still isn't getting anywhere it backs up turning toward the open side
## and plans a fresh path; a car it keeps bumping into (traffic, another cruiser) is let through
## for a moment; and the Heist node respawns a hopeless car out of sight as a last resort.
func host_drive(delta: float, target: Vector3, tvel: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	_tick += 1
	_no_direct_t -= delta
	_ghost_t -= delta
	_pass_t -= delta
	if _ghost_t <= 0.0 and not _ghosted.is_empty():
		_unghost()
	var pos := global_position
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var to := target - pos
	to.y = 0.0
	var dist := to.length()
	# a car that's done drives off along the roads at an easy pace, lights off
	var top := MAX_SPEED * 0.6 if leaving else MAX_SPEED
	var want_speed := top
	_repath_t -= delta
	if _repath_t <= 0.0 and _reverse_t <= 0.0:
		_repath_t = 1.2 + randf() * 0.3
		_plan(space, pos, target, dist)
	while not _direct and _path_i < _path.size():
		var wp := _path[_path_i] - pos
		wp.y = 0.0
		if wp.length() >= 4.5:
			break
		# near enough to turn for the next point - unless that would cut the corner through a lamp
		# post or a tree on the inside of the bend: then drive right up to this point first
		if wp.length() > 1.6 and wp.dot(fwd) > 0.0 and _path_i + 1 < _path.size() and not _may_cut(space, pos, _path[_path_i + 1]):
			break
		_path_i += 1
	if _direct or _path_i >= _path.size():
		var aim := target + tvel * clampf(dist / 30.0, 0.0, 1.0)
		to = aim - pos
		to.y = 0.0
		want_speed = arrive_speed(dist, tvel.dot(to.normalized()) if to.length() > 0.1 else 0.0, target_rid.is_valid(), top)
	else:
		to = _path[_path_i] - pos
		to.y = 0.0
		# brake in time for the corners coming up
		want_speed = path_speed(_path, _path_i, pos, top)
		# coming up on them along a path: brake in time too (never ram the car we're after)
		if not leaving and dist < 45.0:
			var line := (target - pos) * Vector3(1, 0, 1)
			var arrive := arrive_speed(dist, tvel.dot(line.normalized()) if line.length() > 0.1 else 0.0, target_rid.is_valid(), top)
			want_speed = minf(want_speed, maxf(arrive, 0.0 if _path_i >= _path.size() - 1 else 9.0))
	# stopped right behind another cruiser / nose on the car we're after: wait there until they move
	if _park_ref >= 0.0:
		if leaving or absf(dist - _park_ref) > 3.0:
			_park_ref = -1.0
		else:
			want_speed = 0.0
	# slow traffic in our lane: swing out and go past it
	if _pass_body != null:
		var rel := (_pass_body.global_position - pos) if is_instance_valid(_pass_body) else Vector3.ZERO
		rel.y = 0.0
		if _pass_t <= 0.0 or rel.dot(fwd) < 0.5 or rel.length() > 30.0:
			_pass_body = null
		else:
			var lane := to.normalized() if to.length() > 0.1 else fwd
			to = rel + Vector3.UP.cross(lane) * 3.4 * _pass_side + lane * 5.0
	var want_dir := to.normalized() if to.length() > 0.1 else fwd
	if _tick % 3 == 0:
		_avoid = _feelers(space, pos, fwd)
	var ang := fwd.signed_angle_to(want_dir, Vector3.UP) + _avoid * 0.9
	# never faster than the car can turn toward where it's going (no wide swings into walls)
	if absf(ang) > 0.35:
		want_speed = minf(want_speed, lerpf(top, 7.0, clampf((absf(ang) - 0.35) / 0.8, 0.0, 1.0)))
	if _reverse_t > 0.0:
		_reverse_t -= delta
		speed = move_toward(speed, -7.0, ACCEL * 1.8 * delta)
		# the nose only swings round while the car is really rolling (no turning on the spot)
		yaw += _rev_steer * TURN * 0.9 * clampf(absf(speed) / 5.0, 0.0, 1.0) * delta
		if _reverse_t <= 0.0:
			_repath_t = 0.0
	else:
		speed = move_toward(speed, want_speed, (ACCEL if want_speed > speed else ACCEL * 2.0) * delta)
		var rate := TURN * clampf(absf(speed) / 5.0, 0.3, 1.0)
		yaw += clampf(ang, -rate * delta, rate * delta)
	fwd = Vector3(-sin(yaw), 0.0, -cos(yaw))
	var motion := fwd * speed * delta
	# walls and trees stop us (we slide along them); slopes of the ground don't count
	var in_traffic := false
	var col := move_and_collide(motion, true)
	if col and col.get_normal().y < 0.55:
		var n := col.get_normal()
		n.y = 0.0
		if n.length() > 0.01:
			n = n.normalized()
			var travel := col.get_travel()
			travel.y = 0.0
			_last_hit = col.get_collider()
			var what := _last_hit as Node
			var into := clampf(-fwd.dot(n), 0.0, 1.0) if speed > 0.0 else 1.0
			if what != null and what.is_in_group("vehicles"):
				# a player's car: stop against it, never shove underneath or through it
				motion = travel
				speed = minf(speed, 1.5) if speed > 0.0 else speed * 0.8
			else:
				motion = travel + (motion - travel).slide(n) * 0.8
				if speed > 0.0:
					# a scrape costs some speed, a head-on hit nearly all of it, and the nose
					# comes round to run along the wall instead of pushing into it
					speed = minf(speed, lerpf(9.0, 1.0, clampf(into * 1.5 - 0.5, 0.0, 1.0)))
					var along := fwd.slide(n)
					if _reverse_t <= 0.0 and along.length() > 0.05 and along.normalized().dot(want_dir) > 0.2:
						yaw += clampf(fwd.signed_angle_to(along.normalized(), Vector3.UP), -TURN * 1.6 * delta, TURN * 1.6 * delta)
				else:
					speed *= 0.9
			# traffic in the way (it has stopped for us and can't get out of the way): go round
			# it, and if that doesn't work within a moment squeeze past
			if what != null and (what.is_in_group("traffic") or what is CargoTruck):
				_bump_t += delta
				in_traffic = true
				if _pass_body == null and speed > 0.0 and (what as Node3D).global_position.distance_to(pos) < 12.0:
					_pass_body = what as Node3D
					_pass_side = 1.0 if n.dot(Vector3.UP.cross(fwd)) >= 0.0 else -1.0
					_pass_t = 2.5
				if _bump_t > 0.5 and what is PhysicsBody3D:
					_ghost(what as PhysicsBody3D)
			if _direct and not leaving:
				# clipped a corner going cross-country: plan a proper path for a bit
				_direct = false
				_no_direct_t = 4.0
				_repath_t = 0.0
			if debug and _tick % 20 == 0:
				var nxt2 := _path[_path_i] if _path_i < _path.size() else Vector3.INF
				var shp := col.get_collider_shape() as CollisionShape3D
				var shape_txt := ""
				if shp and shp.shape is BoxShape3D:
					shape_txt = " box %s centre %s" % [str((shp.shape as BoxShape3D).size.snapped(Vector3.ONE * 0.1)), str(shp.global_position.snapped(Vector3.ONE * 0.1))]
				elif shp and shp.shape:
					shape_txt = " %s centre %s" % [shp.shape.get_class(), str(shp.global_position.snapped(Vector3.ONE * 0.1))]
				print("[police %d] bump %s%s n=%s at %s touching at %s next=%s direct=%s" % [id, str(what.get_path()) if what else "?", shape_txt, str(col.get_normal().snapped(Vector3.ONE * 0.01)), str(pos.snapped(Vector3.ONE * 0.1)), str(col.get_position().snapped(Vector3.ONE * 0.1)), str(nxt2.snapped(Vector3.ONE * 0.1)), str(_direct)])
	if not in_traffic:
		_bump_t = maxf(0.0, _bump_t - delta)
	var np := pos + Vector3(motion.x, 0.0, motion.z)
	np.y = lerpf(pos.y, MapBuilder.height(np.x, np.z) + 0.05, minf(1.0, delta * 15.0))
	if _tick % 3 == 0:
		var hf := MapBuilder.height(np.x + fwd.x * 1.8, np.z + fwd.z * 1.8)
		var hb := MapBuilder.height(np.x - fwd.x * 1.8, np.z - fwd.z * 1.8)
		_pitch = lerpf(_pitch, atan2(hf - hb, 3.6), 0.5)
	vel = (np - pos) / maxf(delta, 0.0001)
	global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _pitch), np)
	_check_stuck(delta, np, want_speed, space, dist)


## How fast the path ahead allows right now: full speed on the straights, braking in time for
## each bend in the next 45 m (a string of small bends close together counts as one corner).
static func path_speed(path: PackedVector3Array, i: int, pos: Vector3, top: float) -> float:
	var v := top
	var prev := Vector2(pos.x, pos.z)
	var d := 0.0
	var j := i
	while j + 1 < path.size() and d < 45.0:
		var a := Vector2(path[j].x, path[j].z)
		d += prev.distance_to(a)
		# how much the path turns over the 10 m after this point
		var bend := 0.0
		var run := 0.0
		var dir_in := a - prev
		var p0 := a
		var k := j
		while k + 1 < path.size() and run < 10.0:
			var b := Vector2(path[k + 1].x, path[k + 1].z)
			var dir_out := b - p0
			if dir_in.length() > 0.05 and dir_out.length() > 0.05:
				bend += absf(dir_in.angle_to(dir_out))
			run += dir_out.length()
			if dir_out.length() > 0.05:
				dir_in = dir_out
			p0 = b
			k += 1
		var corner := lerpf(top, CORNER_SPEED, clampf(bend / 1.3, 0.0, 1.0))
		v = minf(v, sqrt(corner * corner + 2.0 * 12.0 * maxf(d - 3.0, 0.0)))
		prev = a
		j += 1
	return v


## How fast to go when heading straight for the target `dist` metres away: flat out when far,
## then braking in time to end up just behind them at their own speed (`closing` = how fast they
## move along our line; a car needs more room than someone on foot), never running them over.
static func arrive_speed(dist: float, closing: float, target_in_car: bool, top: float = MAX_SPEED) -> float:
	var gap := dist - (5.8 if target_in_car else 4.4)
	return clampf(maxf(closing, 0.0) + sqrt(2.0 * 8.0 * maxf(gap, 0.0)), 0.0, top)


## Pick how to get to the target this second: straight, grid path, or roads.
func _plan(space: PhysicsDirectSpaceState3D, pos: Vector3, target: Vector3, dist: float) -> void:
	_direct = dist < 45.0 and _no_direct_t <= 0.0 and _clear(space, pos, target)
	if _direct:
		return
	var t0 := Time.get_ticks_usec()
	_path = PackedVector3Array()
	# close by: thread through the town grid (round buildings, trees, fences). Further away the
	# roads get us there: quick to work out, and a police car belongs on the road
	if dist < GRID_RANGE:
		_path = PoliceNav.plan(space, pos, target)
	if _path.is_empty():
		_path = Heist.road_path(pos, target, space)
		# no road there, or the roads go the long way round (the target is across a field, or
		# on the next road over): cut across country instead of driving away from them
		var cross := PackedVector3Array()
		if dist >= GRID_RANGE and dist < 150.0 and (_path.is_empty() or Heist.is_detour(Heist.path_len(_path, pos), dist)):
			cross = PoliceNav.plan(space, pos, target)
		if not cross.is_empty():
			_path = cross
		# not on the road right now (a yard, a car park)? find the way out to it through the grid
		elif _path.size() > 1 and pos.distance_to(_path[0]) < GRID_RANGE and not _clear(space, pos, _path[0]):
			var lead := PoliceNav.plan(space, pos, _path[0])
			if not lead.is_empty():
				lead.append_array(_path)
				_path = lead
	if debug and Time.get_ticks_usec() - t0 > 3000:
		print("[police %d] slow path plan: %.1f ms (%d points, %.0f m)" % [id, float(Time.get_ticks_usec() - t0) / 1000.0, _path.size(), dist])
	_path_i = 0
	# skip waypoints behind us (the start cell / the road point we just passed)
	if _path.size() > 1:
		var a := _path[0]
		var b := _path[1]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		if ab.length() > 0.1 and Vector2(pos.x - a.x, pos.z - a.z).dot(ab) > 0.0 and not PoliceNav.blocked_line(space, pos, b):
			_path_i = 1
	_cut_i = -1


## Not getting anywhere although we want to? Back up toward the open side, then re-plan.
func _check_stuck(delta: float, np: Vector3, want_speed: float, space: PhysicsDirectSpaceState3D, dist: float = INF) -> void:
	_check_t -= delta
	if _check_t > 0.0:
		return
	_check_t = 0.5
	var moved := Vector2(np.x - _check_pos.x, np.z - _check_pos.z).length()
	_check_pos = np
	# the long-term timer (the Heist node respawns a hopeless car): how long have we been inside
	# the same few metres although we want to get somewhere? Backing up and trying again counts.
	if _anchor == Vector3.INF or Vector2(np.x - _anchor.x, np.z - _anchor.z).length() > 7.0:
		_anchor = np
		stuck_total = 0.0
	elif want_speed > 3.0 or _reverse_t > 0.0:
		stuck_total += 0.5
	if moved < 0.8 and want_speed > 3.0 and _reverse_t <= 0.0:
		_stuck_t += 0.5
		if _stuck_t >= 1.0 and not leaving and dist < 22.0 and _last_hit != null and is_instance_valid(_last_hit) \
				and ((_last_hit as Node).is_in_group("police") or (_last_hit as Node).is_in_group("vehicles") or (_last_hit as Node).is_in_group("players")):
			# right at the scene with another cruiser (or the car we're after) in the way: stop here
			_stuck_t = 0.0
			_park_ref = dist
			if debug:
				print("[police %d] parks %.0f m from the target behind %s" % [id, dist, str(_last_hit)])
		elif _stuck_t >= 1.0:
			_stuck_t = 0.0
			reversals += 1
			unstucks += 1
			_reverse_t = 1.2
			var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var origin := np + Vector3(0, 0.9, 0)
			var l := _ray(space, origin, fwd.rotated(Vector3.UP, 1.1), 12.0)
			var r := _ray(space, origin, fwd.rotated(Vector3.UP, -1.1), 12.0)
			# backing up while yawing left swings the nose left (toward the clearer side)
			_rev_steer = (1.0 if l > r else -1.0) if absf(l - r) > 0.5 else (1.0 if randf() < 0.5 else -1.0)
			_direct = false
			_no_direct_t = 3.0
			# rammed into another car (traffic waiting for us, another cruiser): let it through
			if _last_hit is PhysicsBody3D and is_instance_valid(_last_hit) and not (_last_hit as Node).is_in_group("vehicles"):
				_ghost(_last_hit as PhysicsBody3D)
	elif moved >= 0.8:
		_stuck_t = 0.0
	_last_hit = null


func _ghost(b: PhysicsBody3D) -> void:
	if (b.collision_layer & 4) == 0 or _ghosted.has(b):
		return
	add_collision_exception_with(b)
	_ghosted.append(b)
	_ghost_t = 3.0


func _unghost() -> void:
	for b in _ghosted:
		if is_instance_valid(b):
			remove_collision_exception_with(b)
	_ghosted.clear()


## Feelers: if something is right ahead, which way is clearer? (+1 = left, -1 = right)
func _feelers(space: PhysicsDirectSpaceState3D, pos: Vector3, fwd: Vector3) -> float:
	var origin := pos + Vector3(0, 0.9, 0)
	var reach := clampf(absf(speed) * 0.6, 6.0, 12.0)
	# a traffic car or a freight truck in our lane? overtake it instead of swerving about behind it
	if _pass_body == null and speed > 3.0:
		var far := clampf(speed * 0.9, 9.0, 18.0)
		var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * far, 4, [get_rid()])
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and hit.collider is Node3D and ((hit.collider as Node).is_in_group("traffic") or hit.collider is CargoTruck):
			var pl := _ray(space, origin, fwd.rotated(Vector3.UP, 0.45), far)
			var pr := _ray(space, origin, fwd.rotated(Vector3.UP, -0.45), far)
			_pass_body = hit.collider as Node3D
			_pass_side = 1.0 if pl >= pr - 2.0 else -1.0   # the left (oncoming) lane unless it's shut
			_pass_t = 3.0
			if debug:
				print("[police %d] overtakes %s on the %s" % [id, str(_pass_body.name), "left" if _pass_side > 0.0 else "right"])
	if _pass_body != null:
		return 0.0
	if _ray(space, origin, fwd, reach) >= reach:
		return 0.0
	var l := _ray(space, origin, fwd.rotated(Vector3.UP, 0.6), reach)
	var r := _ray(space, origin, fwd.rotated(Vector3.UP, -0.6), reach)
	return 1.0 if l >= r else -1.0


## Nothing solid between us and the target?
func _clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var side := (to - from).cross(Vector3.UP)
	side.y = 0.0
	side = side.normalized() * 1.1 if side.length() > 0.01 else Vector3.ZERO
	for off in [Vector3.ZERO, side, -side]:   # as wide as the car
		var q := PhysicsRayQueryParameters3D.create(from + off + Vector3(0, 0.8, 0), to + off + Vector3(0, 0.8, 0), 1, [get_rid()])
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and (hit.normal as Vector3).y <= 0.6:
			return false
	return true


## Distance to the first wall/tree/parked car along a ray (cars we're chasing don't count).
func _ray(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3, length: float) -> float:
	var ex: Array[RID] = [get_rid()]
	if target_rid.is_valid():
		ex.append(target_rid)
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * length, 1 | 4, ex)
	var hit := space.intersect_ray(q)
	if hit.is_empty() or (hit.normal as Vector3).y > 0.6:
		return length
	return origin.distance_to(hit.position)


# ======================================================================== following (clients)
func apply_net(p: Vector3, y: float, pitch: float, f: int) -> void:
	if _net_age > 0.0:
		_net_vel = (p - _net_pos) / maxf(_net_age, 0.05)
	else:
		global_transform = Transform3D(Basis(Vector3.UP, y), p)
		yaw = y
	_net_pos = p
	_net_yaw = y
	_net_pitch = pitch
	_net_age = 0.0001
	leaving = (f & 1) != 0


func client_step(delta: float) -> void:
	if _net_age < 0.0:
		return
	_net_age += delta
	var goal := _net_pos + _net_vel * minf(_net_age, 0.3)
	var pos := global_position
	var k := 1.0 - exp(-delta * 12.0)
	var np := goal if pos.distance_to(goal) > 25.0 else pos.lerp(goal, k)
	yaw = lerp_angle(yaw, _net_yaw, k)
	_pitch = lerpf(_pitch, _net_pitch, k)
	vel = (np - pos) / maxf(delta, 0.0001)
	global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _pitch), np)


func pitch() -> float:
	return _pitch


func _process(delta: float) -> void:
	_blink += delta
	var phase := int(_blink * 5.0) % 2
	var off_b := 3 if _mats.size() > 3 else 2
	_animate_wheels(delta)
	if leaving and leave_t >= hold_t:
		_bar[0].material_override = _mats[2]
		_bar[1].material_override = _mats[off_b]
		_light.visible = false
		if _siren and _siren.playing:
			_siren.stop()
		return
	_bar[0].material_override = _mats[0 if phase == 0 else 2]
	_bar[1].material_override = _mats[1 if phase == 1 else off_b]
	_light.visible = true
	_light.light_color = Color("#ff3b30") if phase == 0 else Color("#2f7bff")
	_light.light_energy = 3.0 if Game.is_night() else 1.2


## Wheels roll and steer from the car's real motion (works the same on host and clients);
## headlights + tail lights come on at night.
func _animate_wheels(delta: float) -> void:
	var night := 1 if Game.is_night() else 0
	if night != _night and _head_mats.size() == 4:
		_night = night
		if _lamp_head:
			_lamp_head.material_override = _head_mats[night]
		if _lamp_tail:
			_lamp_tail.material_override = _head_mats[2 + night]
	if _wheels.is_empty():
		return
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var v := vel.dot(fwd)
	var yaw_rate := wrapf(yaw - _prev_yaw, -PI, PI) / maxf(delta, 0.001)
	_prev_yaw = yaw
	var want := clampf(atan(yaw_rate * 2.9 / maxf(absf(v), 2.0)) * signf(v if absf(v) > 0.3 else 1.0), -0.6, 0.6)
	_steer = lerpf(_steer, want, minf(1.0, delta * 8.0))
	_spin = fmod(_spin + v * delta / WHEEL_R, TAU)
	for i in _wheels.size():
		_wheels[i].rotation = Vector3(_spin, _steer if _wheel_front[i] else 0.0, 0.0)


func net_velocity() -> Vector3:
	return vel
