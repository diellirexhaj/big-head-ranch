class_name Aircraft
extends Vehicle
## An aircraft. It IS a Vehicle (same seats, same owner rules, same smooth copies on other PCs, same resting,
## fuel and saving), only the driving is replaced by flying. Numbers: Defs.VEHICLES[type].plane, sums and the
## feel rules: plane_rules.gd.
##
## How it flies: lift, drag, propeller pull and a side force act on the body as real forces (so speed, climb,
## glide, turn radius and stall speed come out of the numbers). The ATTITUDE is steered by a built-in flying
## teacher: the keys ask for a bank or a pitch rate, the teacher turns the plane there with a strength that
## grows with air speed, keeps turns balanced, holds the height when the keys are let go, stops the nose
## before the wing stalls and rounds out the last metres above the ground.
##
## Keys: W / S throttle lever up / down (S on the ground with the lever at zero = wheel brakes, then a slow
## push back), A / D bank and turn (steer on the ground), SPACE nose up, SHIFT nose down, R put a tipped
## plane back on its wheels, V cockpit view, mouse looks around.

const TRAVEL := 0.22          # wheel travel above the modelled position (m)
const A_PROT := 0.05          # the nose stops rising this far (radians) before the stall angle
const LEVER_UP := 0.7         # throttle lever speed per second
const LEVER_DOWN := 0.9
const HIT_DV := 2.5           # a speed change of this many m/s within one tick is a crash
const TAIL_UP := 0.035        # pitch (radians) the teacher holds on the take-off run of a tailwheel plane
const ROTATE := 0.2           # pitch asked for with "nose up" on the ground
const NOSE_REST := -0.5       # a tipped plane rests on its nose at about this pitch
const GLIDE_KEEP := 1.25      # hands off, engine low: it glides at this many stall speeds
const CUSHION := 0.55         # how hard the thick air near the ground slows a sink (per m/s of sink, per kg)
const CLIMB_KEEP := 1.3       # with power on, pulling keeps at least this many stall speeds (a row may say "climb_keep")
const SAFE_H := 12.0          # full throttle and hands off below this height: it climbs up to it by itself
const AIRBRAKE := 0.1         # drag number added by "S in the air with the throttle shut" (flaps out)

var fp: Dictionary = {}
var lever := 0.0              # throttle lever 0..1; stays where it is put
var in_roll := 0.0            # the stick as the teacher gets it: + = right
var in_pitch := 0.0           # + = nose up
var airborne := false
var agl := 0.0                # metres of air under the wheels
var air_speed := 0.0
var climb := 0.0              # m/s up
var alpha := 0.0
var bank := 0.0
var pitch := 0.0
var stall_warn := 0.0         # 0..1, drives the buzz
var hint := ""                # one line for the pilot (plane_hud.gd shows it)
var stuck := false            # tipped over after a bad arrival: R puts it back
var last_landing: Dictionary = {}
var landings := 0
var edge := 0.0               # 0..1 how hard the valley-rim wind turns the plane back
var flap := 0.0               # 0..1, for show
var air_brake := 0.0          # 0..1: S held in the air with the lever shut (flaps out, steeper way down)

var _vs := 14.0
var _qa := 1.0
var _parts: Dictionary = {}
var _rest_b: Dictionary = {}
var _prop: Node3D
var _disc: Node3D
var _prop_ang := 0.0
var _prop_spd := 0.0
var _seat_pts: Array = []
var _air_t := 0.0             # seconds since a wheel last touched
var _ground_t := 0.0
var _prev_v := Vector3.ZERO
var _crash_t := 0.0
var _hint_t := 0.0
var _look_t := 0.0
var _terrain_ahead := false
var _door_t := 0.0
var _was_air_remote := false
var _snd: PlaneSound
var _skip_hit := 3          # ticks in which a speed jump is not a crash (new owner, put somewhere by hand)


func setup(vname: String, type: String, col: Color, xform: Transform3D, fuel_level: float) -> void:
	fp = (Defs.VEHICLES[type] as Dictionary).plane
	_vs = float(fp.vs)
	super.setup(vname, type, col, xform, fuel_level)
	_qa = PlaneRules.q_area(mass, fp)
	inertia = fp.inertia
	# the air is worked out here (lift, drag): the engine's own blanket damping would be a second, hidden drag
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.3
	add_to_group("planes")
	add_to_group("aircraft")   # the places seat's Starfall strip looks for this group
	_prev_v = Vector3.ZERO


func is_tail() -> bool:
	return bool(fp.get("tail", false))


func _part(n: String) -> Node3D:
	return model.find_child(n, true, false) as Node3D


func _build_model() -> void:
	mscale = 1.0
	model = Toon.model(def.model)
	if model == null:
		model = Node3D.new()
	model.rotation.y = PI
	add_child(model)
	Toon.apply(model, 0.0)
	# every part that carries the "paint" colour is repainted, not only the fuselage
	_paint_meshes.clear()
	_paint_from = Color(0, 0, 0, 0)
	for n in Toon._all_meshes(model):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			if src and src.resource_name.to_lower() == "paint":
				_paint_meshes.append(mi)
				break
	VehicleExtras.attach(self)
	_prop = _part("prop")
	_disc = _part("prop_disc")
	if _disc is MeshInstance3D:
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(0.2, 0.2, 0.24, 0.2)
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		(_disc as MeshInstance3D).material_override = bm
		(_disc as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_disc.visible = false
	for pn: String in ["aileron_l", "aileron_r", "flap_l", "flap_r", "elevator", "rudder", "door_l", "door_r", "canopy", "yoke", "yoke_r", "needle_speed", "needle_alt", "needle_rpm"]:
		var nd := _part(pn)
		if nd:
			_parts[pn] = nd
			_rest_b[pn] = nd.transform.basis
	# seats: where the model says the hips rest
	var to_body := Basis(Vector3.UP, PI)
	for i in int(def.get("seats", 2)):
		var sn := _part("seat_%d" % i)
		if sn:
			_seat_pts.append(to_body * _rel_xform(sn, model).origin)
		else:
			_seat_pts.append(Vector3(0.0, 1.0, -0.1 + 0.9 * i))
	# wheels: two main wheels and a tail or nose wheel
	var third := "wheel-tail" if is_tail() else "wheel-nose"
	var names := ["wheel-front-left", "wheel-front-right", third]
	var radii: Array = []
	for i in names.size():
		var wn := _part(names[i])
		var center_model := Vector3((0.95 if i == 0 else -0.95) if i < 2 else 0.0, 0.38 if i < 2 else 0.9, 0.55 if i < 2 else -3.9)
		var radius := 0.38 if i < 2 else 0.12
		var pivot := Node3D.new()
		pivot.name = "WheelPivot%d" % i
		model.add_child(pivot)
		if wn:
			var rel := _rel_xform(wn, model)
			var waabb := AABB(Vector3(-0.15, -0.3, -0.3), Vector3(0.3, 0.6, 0.6))
			if wn is MeshInstance3D and (wn as MeshInstance3D).mesh:
				waabb = (wn as MeshInstance3D).mesh.get_aabb()
			center_model = rel * waabb.get_center()
			radius = maxf(waabb.size.y * 0.5, 0.08)
			wn.get_parent().remove_child(wn)
			pivot.add_child(wn)
			wn.transform = Transform3D(rel.basis, rel.origin - center_model)
		pivot.position = center_model
		var body_pos := to_body * center_model
		wheels.append({"node": pivot, "rest_y": center_model.y, "px": center_model.x, "pz": center_model.z, "py": center_model.y,
			"front": i < 2, "left": i == 0, "main": i < 2, "pos": body_pos, "radius": radius, "comp": TRAVEL, "last_len": -1.0,
			"grounded": false, "spin": 0.0, "spin_v": 0.0, "slip": 0.0, "surface": "default", "rot": Vector3.ZERO})
		radii.append(radius)
	wheel_radius = float(radii.max())
	# springs: each wheel carries its share of the weight at its modelled height
	var zm: float = (wheels[0].pos as Vector3).z
	var zt: float = (wheels[2].pos as Vector3).z
	var share_t := clampf((0.0 - zm) / (zt - zm), 0.05, 0.4)
	var soft := float(fp.get("soft", 1.0))
	for i in wheels.size():
		var w: Dictionary = wheels[i]
		var share := share_t if i == 2 else (1.0 - share_t) * 0.5
		var sc := 0.045 if i == 2 else 0.09 * soft
		var wm := float(def.mass) * share
		w["m"] = wm
		w["sc"] = sc
		w["k"] = wm * PlaneRules.G / sc
		w["c"] = 2.0 * 0.6 * sqrt(float(w.k) * wm)
	# solid parts
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for bx: Array in fp.get("boxes", []):
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = bx[1]
		cs.shape = sh
		cs.position = bx[0]
		if bx.size() > 2:
			cs.rotation = bx[2]
		add_child(cs)
		lo = lo.min((bx[0] as Vector3) - (bx[1] as Vector3) * 0.5)
		hi = hi.max((bx[0] as Vector3) + (bx[1] as Vector3) * 0.5)
	_half_w = 0.6
	_length = (hi.z - lo.z) if hi.z > lo.z else 7.0
	# landing light
	var sl := SpotLight3D.new()
	sl.position = Vector3(0, 1.0, lo.z - 0.2 if lo.z < 0.0 else -2.3)
	sl.rotation.x = -0.1
	sl.spot_range = 60.0
	sl.spot_angle = 30.0
	sl.light_energy = 4.0
	sl.light_color = Color(1.0, 0.95, 0.8)
	sl.visible = false
	sl.shadow_enabled = false
	add_child(sl)
	headlights.append(sl)
	cargo_root = Node3D.new()
	cargo_root.name = "Cargo"
	model.add_child(cargo_root)
	cargo_root.transform = Transform3D(to_body, Vector3.ZERO).affine_inverse()


func _apply_kit_visuals() -> void:
	pass   # no snow cap, no car parts


func apply_upgrades(up: Dictionary) -> void:
	upgrades = up.duplicate()   # the car garage has nothing for a plane


func half_width() -> float:
	return _half_w


func chase_extra() -> float:
	return 3.0


func seat_transform(i: int) -> Transform3D:
	_net_frame()
	var local: Vector3 = _seat_pts[clampi(i, 0, _seat_pts.size() - 1)] if not _seat_pts.is_empty() else Vector3(0, 1, 0)
	var t := global_transform
	return Transform3D(t.basis.orthonormalized(), t * local)


func span() -> float:
	return float(fp.get("span", 10.0))


## Is it flying (also true on a friend's PC, from the news)?
func is_flying() -> bool:
	if freeze and Net.is_online() and not is_multiplayer_authority():
		return (lamp_bits & 1) != 0
	return airborne


## Height above the ground under it (cheap sum for friends' PCs, the true ray for the pilot's).
func height_now() -> float:
	if freeze and Net.is_online() and not is_multiplayer_authority():
		return maxf(global_position.y - MapBuilder.height(global_position.x, global_position.z), 0.0)
	return agl


## May a rider step out right now? (Not while it is in the air or still rolling fast.)
func can_leave() -> bool:
	return not is_flying() and net_velocity().length() < 6.0


# ======================================================================== interaction
func get_prompt(p: Node) -> String:
	if p.carrying == "xmas_tree" or String(p.carrying).begins_with("goods:"):
		return super.get_prompt(p)
	var drv := Game.driver_of(String(name))
	if drv == 0:
		return "E: Fly the %s" % def.name
	return "E: Ride with %s" % Net.player_name(drv)


func driver_prompt() -> String:
	var t := ""
	if upside_t > 1.5 or stuck:
		t = "R: Put the plane back on its wheels"
	if fuel <= 0.01:
		t += "  OUT OF FUEL"
	return t


func on_seats_changed() -> void:
	super.on_seats_changed()
	_skip_hit = 3
	_door_t = 1.4   # the door swings open for whoever gets in or out


# ======================================================================== input
func _read_input(delta: float) -> void:
	var drv := Game.driver_of(String(name))
	var t_up := 0.0
	var t_dn := 0.0
	var roll := 0.0
	var pit := 0.0
	if drv != 0 and drv == Net.my_id():
		var p := get_tree().get_first_node_in_group("local_player")
		if p and p.is_bot and p.bot:
			t_up = p.bot.car_throttle
			t_dn = p.bot.car_brake
			roll = -p.bot.car_steer
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			t_up = Input.get_action_strength("accelerate")
			t_dn = Input.get_action_strength("brake")
			roll = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
			pit = Input.get_action_strength("plane_up") - Input.get_action_strength("plane_down")
			if Input.is_action_just_pressed("flip_car") and (upside_t > 1.5 or stuck):
				_flip_back()
			if Input.is_action_just_pressed("headlights"):
				lights_on = not lights_on
	var direct := false
	if not test_input.is_empty():
		# the flight check tool: "thr" puts the lever straight to a value
		direct = test_input.has("thr")
		if direct:
			lever = clampf(float(test_input.thr), 0.0, 1.0)
		t_dn = float(test_input.get("b", 0.0))
		roll = float(test_input.get("roll", 0.0))
		pit = float(test_input.get("pitch", 0.0))
	parked = drv == 0 and test_input.is_empty()
	if not direct:
		lever = clampf(lever + (t_up * LEVER_UP - t_dn * LEVER_DOWN) * delta, 0.0, 1.0)
	if parked or stuck or _crash_t > 0.0:
		lever = 0.0
		roll = 0.0
		pit = 0.0
	air_brake = move_toward(air_brake, t_dn if (lever <= 0.001 and airborne and not stuck) else 0.0, delta * 2.0)
	var want := lever if fuel > 0.0 else 0.0
	throttle = move_toward(throttle, want, delta * 2.5)
	brake = t_dn if lever <= 0.001 and not parked else 0.0
	_pedal_b = brake
	# braked to a stop: it stands a moment before the same key starts the slow push back
	var fwd_v := -(global_transform.basis.inverse() * linear_velocity).z
	if brake <= 0.05:
		_stop_pause = 0.0
	elif fwd_v > 1.0:
		_stop_pause = 0.6
	elif _stop_pause > 0.0:
		_stop_pause -= delta
	in_roll = move_toward(in_roll, clampf(roll, -1.0, 1.0), delta * 4.0)
	in_pitch = move_toward(in_pitch, clampf(pit, -1.0, 1.0), delta * 5.0)
	# standing still with the lever shut: it holds itself like a parked car until the next push of a key
	var spd := linear_velocity.length()
	if parked:
		_hold = true
		_hold_t = 0.0
	elif lever > 0.02 or brake > 0.05:
		_hold = false
		_hold_t = 0.0
	elif spd < 0.6 and not airborne:
		_hold_t += delta
		if _hold_t > 0.7:
			_hold = true
	else:
		_hold_t = 0.0


# ======================================================================== physics
func _simulate(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var xf := global_transform
	var b := xf.basis.orthonormalized()
	var right := b.x
	var up := b.y
	var fwd := -b.z
	var com_world := xf * center_of_mass
	var vel := linear_velocity
	var speed := vel.length()
	var vl := b.inverse() * vel
	var vf := -vl.z
	air_speed = speed
	climb = vel.y
	pitch = asin(clampf(fwd.y, -1.0, 1.0))
	bank = atan2(-right.y, up.y)
	# ---- a crash shows as a speed change no force of ours can make
	if _skip_hit > 0:
		_skip_hit -= 1
		_prev_v = vel
	if (vel - _prev_v).length() > HIT_DV and _crash_t <= 0.0 and speed + _prev_v.length() > 6.0:
		_on_crash(_prev_v)
		vel = linear_velocity
	# ---- air under the wheels (one ray)
	var dq := PhysicsRayQueryParameters3D.create(com_world, com_world + Vector3.DOWN * 90.0, 1)
	dq.exclude = [get_rid()]
	var dh := space.intersect_ray(dq)
	agl = maxf((com_world.y - (dh.position as Vector3).y) - center_of_mass.y, 0.0) if not dh.is_empty() else maxf(com_world.y - center_of_mass.y - MapBuilder.height(com_world.x, com_world.z), 90.0)   # higher than the ray: the ground sum
	# ---- wheels
	var hold_pull := Vector3.ZERO
	if (parked or _hold) and speed < 1.0:
		if _hold_at == Vector3.INF or global_position.distance_to(_hold_at) > 0.6:
			_hold_at = global_position
		hold_pull = (_hold_at - global_position) * HOLD_SPRING
	else:
		_hold_at = Vector3.INF
	var grounded := 0
	var mains := 0
	var roll_res := float(fp.get("roll_res", 0.05))
	var brake_a := float(fp.get("brake", 4.5))
	for i in wheels.size():
		var w: Dictionary = wheels[i]
		var sc := float(w.sc)
		var mount: Vector3 = xf * ((w.pos as Vector3) + Vector3(0, TRAVEL, 0))
		var ray_len: float = TRAVEL + sc + float(w.radius) + 0.2
		var q := PhysicsRayQueryParameters3D.create(mount, mount - up * ray_len, 1 | 4)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			w.grounded = false
			w.last_len = -1.0
			w.comp = lerpf(float(w.comp), TRAVEL + sc, 0.2)
			w.slip = 0.0
			continue
		grounded += 1
		if bool(w.main):
			mains += 1
		w.grounded = true
		var contact: Vector3 = hit.position
		var n: Vector3 = hit.normal
		var spring_len := mount.distance_to(contact) - float(w.radius)
		var comp := (TRAVEL + sc) - spring_len
		var dlen := 0.0 if float(w.last_len) < 0.0 else (spring_len - float(w.last_len)) / delta
		w.last_len = spring_len
		w.comp = spring_len
		var wm := float(w.m)
		var load := clampf(float(w.k) * comp - float(w.c) * dlen, 0.0, wm * PlaneRules.G * 5.0)
		var surf := "default"
		var col: Object = hit.collider
		if col and col.has_meta("surface"):
			surf = str(col.get_meta("surface"))
		w.surface = surf
		var mu: float = SURFACE_GRIP.get(surf, 0.8)
		var w_fwd := fwd - n * fwd.dot(n)
		if w_fwd.length_squared() < 0.0001:
			continue
		w_fwd = w_fwd.normalized()
		var w_right := w_fwd.cross(n)
		var pv := linear_velocity + angular_velocity.cross(contact - com_world)
		var lat_v := pv.dot(w_right)
		var lon_v := pv.dot(w_fwd)
		var lat_f := -lat_v * wm * 8.0 * (1.0 if bool(w.main) else 0.3)   # the small wheel swivels
		var lon_f := 0.0
		if bool(w.main) and brake > 0.05:
			if lon_v > 0.5:
				lon_f -= brake * brake_a * float(def.mass) * 0.5
			elif lon_v > -1.5 and _stop_pause <= 0.0:
				lon_f -= brake * 1.6 * float(def.mass) * 0.5 * clampf((lon_v + 1.5) / 0.6, 0.0, 1.0)   # slow push back
		if parked or _hold or stuck:
			lon_f = (hold_pull.dot(w_fwd) - lon_v * 8.0) * wm
			lat_f = (hold_pull.dot(w_right) - lat_v * 8.0) * wm
		lon_f -= clampf(lon_v, -8.0, 8.0) * wm * roll_res * (1.0 if surf == "asphalt" or surf == "ice" else 1.8)
		var max_f := mu * 1.15 * maxf(load, wm * PlaneRules.G * 0.15)
		var total := Vector2(lat_f, lon_f)
		var slipping := false
		if total.length() > max_f:
			total = total.normalized() * max_f
			slipping = true
		w.slip = clampf(absf(lat_v) / 5.0, 0.0, 1.0) if slipping else 0.0
		apply_force(n * load, contact - global_position)
		apply_force(w_right * total.x, contact.lerp(com_world, 0.65) - global_position)
		apply_force(w_fwd * total.y, contact.lerp(com_world, 0.9) - global_position)
	var on_ground := grounded > 0
	# ---- touchdown / lift-off
	if on_ground:
		if airborne and _air_t > 0.35:
			_on_touchdown(_prev_v, vl.x, vf)
		_air_t = 0.0
		_ground_t += delta
		airborne = false
	else:
		_air_t += delta
		if _air_t > 0.12 and agl > 0.25:
			airborne = true
			_ground_t = 0.0
	# ---- air forces
	alpha = atan2(-vl.y, maxf(vf, 0.5)) if speed > 1.0 else 0.0
	var thin := PlaneRules.ceiling_room(global_position.y, PlanesExt.CEILING + 40.0, 80.0)   # the air thins out above the ceiling
	var qa := _qa * (0.6 + 0.4 * thin)
	var lift_c := PlaneRules.cl(alpha, fp)
	var ge := 0.0
	var half_span := span() * 0.5
	if agl < half_span:
		ge = (1.0 - agl / half_span)
		ge *= ge
	var drag_c := PlaneRules.cd(alpha, lift_c, fp) - float(fp.ki) * lift_c * lift_c * 0.5 * ge + float(fp.get("airbrake", AIRBRAKE)) * air_brake
	var dyn := qa * speed * speed
	if speed > 0.5:
		var vdir := vel / speed
		var lift_dir := right.cross(vdir)
		if lift_dir.length_squared() > 0.0001:
			var lift := dyn * lift_c * (1.0 + 0.1 * ge)
			if mains > 0 and lever < 0.3:
				lift *= 0.5   # down and throttled back: the wing is unloaded so it stays down
			apply_central_force(lift_dir.normalized() * lift)
		apply_central_force(-vdir * dyn * drag_c)
		# the fuselage and fin push it to fly where the nose points
		apply_central_force(-right * vl.x * speed * mass * 0.11)
		# cushion: sinking into the thick air near the ground is slowed
		if ge > 0.0 and climb < 0.0 and not on_ground:
			apply_central_force(Vector3.UP * mass * minf(-climb, 6.0) * CUSHION * ge)
	if _crash_t <= 0.0 and not stuck:
		apply_central_force(fwd * PlaneRules.thrust(throttle, vf, fp) * (0.5 + 0.5 * thin))
	else:
		apply_central_force(-vel * mass * 1.2)   # a tipped plane skids to a stop in the snow
	# ---- the flying teacher
	var auth := PlaneRules.authority(speed, fp)
	var w_pitch := angular_velocity.dot(right)
	var w_yaw := angular_velocity.dot(up)
	var w_roll := angular_velocity.dot(fwd)
	var bank_max := deg_to_rad(float(fp.bank))
	var roll_rate := deg_to_rad(float(fp.roll_rate))
	var pitch_rate := deg_to_rad(float(fp.pitch_rate))
	var p_cmd := 0.0
	var q_cmd := 0.0
	var r_cmd := 0.0
	var a_p := auth
	var a_q := auth
	var a_r := minf(auth, 1.0)
	_edge_update()
	hint = ""
	stall_warn = 0.0
	if stuck or _crash_t > 0.0:
		_crash_t = maxf(_crash_t - delta, 0.0)
		# tipped: it comes to rest on its nose and main wheels, tail in the air
		if on_ground or agl < 1.5:
			q_cmd = clampf((float(fp.get("tip_pitch", NOSE_REST)) - pitch) * 3.0, -1.5, 1.5)
			p_cmd = clampf((float(fp.get("tip_bank", 0.0)) - bank) * 3.0, -1.0, 1.0)
			a_q = 0.9
			a_p = 0.9
			a_r = 0.6
		else:
			a_q = 0.0
			a_p = 0.0
			a_r = 0.0
		if not stuck and _crash_t <= 0.0:
			stuck = true
	elif not on_ground:
		# --- in the air
		a_p = maxf(a_p, 0.12)
		a_q = maxf(a_q, 0.12)
		a_r = maxf(a_r, 0.12)
		var bank_t := in_roll * bank_max
		if edge > 0.0:
			bank_t = lerpf(bank_t, _edge_side() * bank_max * 0.85, edge)
		p_cmd = clampf((bank_t - bank) * 2.2, -roll_rate, roll_rate)
		var om := clampf(PlaneRules.turn_rate(bank, maxf(speed, _vs * 0.7)), -0.9, 0.9) * minf(auth, 1.0)
		var turn := Vector3.UP * -om
		var slip := atan2(vl.x, maxf(vf, 1.0))
		r_cmd = turn.dot(up) - slip * 2.0
		if absf(in_pitch) > 0.05:
			q_cmd = in_pitch * pitch_rate
		else:
			# hands off: neither climbing nor sinking - but full throttle close to the ground means "up and away":
			# it climbs to a safe height by itself and levels off there
			var want_climb := clampf((SAFE_H - agl) * 0.4, 0.0, 2.5) if lever > 0.6 else 0.0
			q_cmd = clampf((want_climb - climb) * 0.045, -0.3, 0.3)
		q_cmd += turn.dot(right)                         # the pull a balanced turn needs
		# rounding out: the last metres above the ground with little power
		var land_pitch := 0.15 if is_tail() else 0.08
		if agl < 3.5 and climb < -1.0 and throttle < 0.5 and in_pitch > -0.05:
			q_cmd = maxf(q_cmd, clampf((land_pitch - pitch) * 2.0, 0.0, pitch_rate))
		# under the ceiling the nose will not go up any more
		var room := PlaneRules.ceiling_room(global_position.y, PlanesExt.CEILING, 40.0)
		if room < 1.0 and climb > 0.0:
			q_cmd = minf(q_cmd, lerpf(-0.12, q_cmd, room))
			hint = "The air is too thin up here - level off"
		if pitch > deg_to_rad(float(fp.pitch_up)):
			q_cmd = minf(q_cmd, (deg_to_rad(float(fp.pitch_up)) - pitch) * 3.0)
		if pitch < -deg_to_rad(float(fp.pitch_down)):
			q_cmd = maxf(q_cmd, (-deg_to_rad(float(fp.pitch_down)) - pitch) * 3.0)
		# with power on, pulling never slows it below a good climbing speed (no hanging on the stall buzz);
		# throttled back or close to the ground (rounding out) it may fly slower
		var keep_f := smoothstep(2.5, 12.0, agl)   # fades in above the ground, so lift-off and rounding out stay free
		if throttle > 0.3 and in_pitch > 0.05:
			q_cmd = minf(q_cmd, lerpf(q_cmd, (speed - _vs * float(fp.get("climb_keep", CLIMB_KEEP))) * 0.12 + turn.dot(right), keep_f))
		elif absf(in_pitch) <= 0.05:
			# hands off without the power to stay level: a quiet glide at a good speed, not a mush on the buzzer
			q_cmd = minf(q_cmd, lerpf(q_cmd, (speed - _vs * GLIDE_KEEP) * 0.12 + turn.dot(right), keep_f))
		# stall protection: the nose stops before the wing gives up
		var a_lim := PlaneRules.stall_angle(fp) - A_PROT
		if speed > 3.0:
			q_cmd = minf(q_cmd, (a_lim - alpha) * 7.0)
			stall_warn = smoothstep(a_lim - 0.06, a_lim + 0.01, alpha) * (1.0 if speed < _vs * 1.5 else 0.0)
		_low_look(delta, space, com_world, vel)
		if edge > 0.05:
			hint = "Strong wind over the valley rim - turning back"
		elif _terrain_ahead or (agl < 30.0 and climb < -4.5 and agl / maxf(-climb, 0.1) < 3.0):
			hint = "Too low - pull up (SPACE)"
		elif stall_warn > 0.6 and in_pitch > 0.3:
			hint = "Too slow to climb steeper - more throttle (W)"
	else:
		# --- on the ground
		a_p = maxf(a_p, 0.8)
		p_cmd = clampf(-bank * 3.0, -1.0, 1.0)
		var steer_auth := clampf(1.0 - speed / (_vs * 1.2), 0.22, 1.0)
		r_cmd = -in_roll * clampf(absf(vf) / 4.0, 0.0, 1.0) * 1.0 * steer_auth * signf(vf + 0.01)
		a_r = 1.0 if mains > 0 else a_r
		var slow_reach := _vs * 0.45
		if in_pitch > 0.05 and vf > slow_reach:
			q_cmd = clampf((ROTATE * in_pitch - pitch) * 3.0, -pitch_rate, pitch_rate)
		elif vf > slow_reach and lever > 0.3:
			# the take-off run: tail up (a nosewheel plane just rolls level); left alone it lifts its own nose late
			var run_pitch := TAIL_UP if is_tail() else minf(pitch, 0.02)
			run_pitch = lerpf(run_pitch, ROTATE * 0.6, smoothstep(_vs * 1.12, _vs * 1.28, vf))
			q_cmd = clampf((run_pitch - pitch) * 2.5, -pitch_rate, pitch_rate)
			a_q = maxf(a_q, clampf((vf - slow_reach) / (_vs * 0.25), 0.0, 0.75))   # the tail comes up early in the run
			if not is_tail() and vf < _vs * 1.12:
				a_q = 0.0
		else:
			a_q = 0.0
		if a_q > 0.0 and lever > 0.6 and vf > _vs * 1.08 and in_pitch < 0.05:
			hint = "Hold SPACE to lift off"
	var inr: Vector3 = fp.inertia
	apply_torque(right * inr.x * 5.0 * a_q * (q_cmd - w_pitch) + up * inr.y * 4.0 * a_r * (r_cmd - w_yaw) + fwd * inr.z * 6.0 * a_p * (p_cmd - w_roll))
	# ---- tipped over / on its back
	if (up.dot(Vector3.UP) < 0.5 or stuck) and speed < 3.0:
		upside_t += delta
	else:
		upside_t = 0.0
	# ---- fuel, lamps, what friends see
	fuel = maxf(0.0, fuel - throttle * delta * float(fp.get("fuel_rate", 0.0006)))
	_fuel_report_t += delta
	if _fuel_report_t > 5.0 and Game.driver_of(String(name)) == Net.my_id():
		_fuel_report_t = 0.0
		Game.request("fuel_report", [String(name), fuel])
	var has_pilot := Game.driver_of(String(name)) != 0 or not test_input.is_empty()
	var lit := lights_on or (Game.is_night() and has_pilot)
	lamp_bits = (1 if airborne else 0) | (2 if lit else 0)
	_rpm = lerpf(_rpm, (0.14 + 0.86 * throttle) if (has_pilot and fuel > 0.0 and not stuck) else 0.0, 0.06)
	steer = in_roll                    # rides in the car's "steering" news: ailerons and rudder for the friends
	drift_amount = clampf(q_cmd / maxf(pitch_rate, 0.01), -1.0, 1.0) * 0.34 if not on_ground or a_q > 0.0 else 0.0   # ... and the elevator (kept under the car code's smoke mark)
	flap = move_toward(flap, maxf(0.6 if (speed < _vs * 1.6 and throttle < 0.45 and airborne) else 0.0, air_brake), delta * 0.8)
	_prev_v = linear_velocity


## Looks ahead a few times a second: is there ground in the way within three seconds of flight?
func _low_look(delta: float, space: PhysicsDirectSpaceState3D, from: Vector3, vel: Vector3) -> void:
	_look_t -= delta
	if _look_t > 0.0:
		return
	_look_t = 0.2
	_terrain_ahead = false
	if vel.length() < _vs * 0.8 or throttle < 0.2 and agl < 12.0:
		return   # slow and throttled back near the ground = landing, no nagging
	var q := PhysicsRayQueryParameters3D.create(from, from + vel * 3.0, 1)
	q.exclude = [get_rid()]
	_terrain_ahead = not space.intersect_ray(q).is_empty()


func _edge_update() -> void:
	if PlanesExt.edge_off:
		edge = 0.0
		return
	var r := PlanesExt.edge_rect()
	edge = PlaneRules.edge_push_rect(Vector2(global_position.x, global_position.z), r, PlanesExt.EDGE_BAND)
	if edge > 0.0:
		# already heading home: no push
		var c := r.get_center()
		var home := Vector3(c.x - global_position.x, 0.0, c.y - global_position.z).normalized()
		var f := -global_transform.basis.z
		f.y = 0.0
		if f.length() > 0.01 and f.normalized().dot(home) > 0.75:
			edge = 0.0


## Which way to bank to turn home: +1 right, -1 left.
func _edge_side() -> float:
	var c := PlanesExt.edge_rect().get_center()
	var home := Vector3(c.x - global_position.x, 0.0, c.y - global_position.z)
	var f := -global_transform.basis.z
	return -1.0 if f.cross(home).y > 0.0 else 1.0


func _on_touchdown(v_before: Vector3, slip: float, v_fwd: float) -> void:
	var sink := maxf(-v_before.y, 0.0)
	var g := PlaneRules.grade_landing(sink, rad_to_deg(bank), rad_to_deg(pitch), slip, v_fwd, fp)
	landings += 1
	last_landing = {"grade": g, "sink": sink, "bank": rad_to_deg(bank), "pitch": rad_to_deg(pitch), "slip": slip, "speed": v_fwd, "n": landings}
	var mine := Game.driver_of(String(name)) == Net.my_id() and Game.driver_of(String(name)) != 0
	_puff(0.5 + sink * 0.25 + (0.6 if g != PlaneRules.GOOD else 0.0))
	if g == PlaneRules.ROUGH:
		# a bump: it hops back up a little and skids
		linear_velocity.y = maxf(linear_velocity.y, sink * 0.45)
		linear_velocity -= global_transform.basis.x * slip * 0.3
		_prev_v = linear_velocity
		if mine:
			Events.toast.emit("Bumpy landing! Flatter and slower next time.")
	elif g == PlaneRules.BAD:
		_tip_over()
	elif mine and v_fwd > _vs * 0.6:
		Events.toast.emit("Smooth landing!")


func _on_crash(v_before: Vector3) -> void:
	if stuck:
		return
	if not airborne and v_before.length() < 9.0:
		return   # a bump while taxiing
	_puff(1.6)
	_tip_over()


## Nobody dies, nothing explodes: the plane ends up nose in the snow and waits to be put back.
func _tip_over() -> void:
	_crash_t = 1.2
	lever = 0.0
	linear_velocity *= 0.45
	linear_velocity.y = clampf(linear_velocity.y, -2.0, 2.0)
	angular_velocity *= 0.3
	_prev_v = linear_velocity
	_puff(1.8)
	if Game.driver_of(String(name)) == Net.my_id() and Game.driver_of(String(name)) != 0:
		Events.toast.emit("The plane tipped over. Nobody is hurt - press R to put it back on its wheels.")


func _puff(size: float) -> void:
	var w := get_tree().get_first_node_in_group("world")
	if w == null or not w.has_method("spawn_puff"):
		return
	var at := global_position
	at.y = MapBuilder.height(at.x, at.z) + 0.2 if agl > 3.0 else global_position.y + 0.2
	for i in clampi(int(size * 2.0), 1, 5):
		var off := global_transform.basis.x * (float(i % 3) - 1.0) * 1.0 - global_transform.basis.z * float(i / 3) * 0.8
		w.spawn_puff(at + off, Color(0.96, 0.97, 1.0), clampf(size, 0.4, 2.2))


## A tool or a test moved the plane or gave it a speed by hand: that is not a crash.
func hand_moved() -> void:
	_skip_hit = 3
	_rest_end()


func _flip_back() -> void:
	_skip_hit = 3
	_rest_end()
	var f := -global_transform.basis.z
	var yaw := atan2(-f.x, -f.z)
	var at := global_position
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 6, 0), at + Vector3(0, -40, 0), 1)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		at = hit.position
	var rest_pitch := ground_pitch()
	global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, rest_pitch), at + Vector3(0, 0.45, 0))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_prev_v = Vector3.ZERO
	upside_t = 0.0
	stuck = false
	_crash_t = 0.0
	airborne = false
	_air_t = 0.0


## The pitch it stands at on its three wheels.
func ground_pitch() -> float:
	if wheels.size() < 3:
		return 0.0
	var m: Vector3 = wheels[0].pos
	var t: Vector3 = wheels[2].pos
	if absf(t.z - m.z) < 0.1:
		return 0.0
	return atan(((t.y - float(wheels[2].radius)) - (m.y - float(wheels[0].radius))) / (t.z - m.z))


func _animate_wheels(delta: float, remote: bool) -> void:
	var speed := -(global_transform.basis.inverse() * net_velocity()).z
	var flying := is_flying()
	for i in wheels.size():
		var w: Dictionary = wheels[i]
		var rolling := (remote and not flying) or (not remote and bool(w.grounded))
		if rolling:
			w.spin_v = speed / float(w.radius)
		else:
			w.spin_v = float(w.spin_v) * exp(-delta * 0.8)   # spins down in the air
		w.spin = fmod(float(w.spin) + float(w.spin_v) * delta, TAU)
		w.rot = Vector3(-float(w.spin), (steer * (0.5 if is_tail() else -0.45)) if not bool(w.main) else 0.0, 0)
		if not remote:
			var want := float(w.rest_y) + clampf(TRAVEL - float(w.comp), -0.1, 0.08)
			w.py = lerpf(float(w.py), want, 0.3)


# ======================================================================== looks (every PC, once per picture)
func _cartoon_body(delta: float) -> void:
	if model == null or delta <= 0.0:
		return
	_plant_wheels()
	var dt := minf(delta, 0.05)
	# a friend's copy: puff when it touches down
	if freeze:
		var fly := is_flying()
		if _was_air_remote and not fly and _net_v.y < -0.8:
			_puff(0.5 - _net_v.y * 0.25)
		_was_air_remote = fly
	# propeller
	_prop_spd = lerpf(_prop_spd, _rpm, 1.0 - exp(-3.0 * dt))
	if _prop:
		_prop_ang = fmod(_prop_ang + (_prop_spd * 55.0) * dt, TAU)
		_prop.rotation.z = _prop_ang
		_prop.visible = _prop_spd < 0.5
	if _disc:
		_disc.visible = _prop_spd > 0.22
	# control surfaces follow the stick
	var ail := clampf(steer, -1.0, 1.0) * 0.38
	var elev := clampf(drift_amount / 0.34, -1.0, 1.0) * 0.4
	_turn_part("aileron_r", Vector3.RIGHT, ail)
	_turn_part("aileron_l", Vector3.RIGHT, -ail)
	_turn_part("elevator", Vector3.RIGHT, elev)
	_turn_part("rudder", Vector3.UP, clampf(steer, -1.0, 1.0) * 0.3)
	_turn_part("flap_l", Vector3.RIGHT, -flap * 0.5)
	_turn_part("flap_r", Vector3.RIGHT, -flap * 0.5)
	if bool(fp.get("wheel_yoke", false)):
		# control wheels on columns: they turn with the bank and slide out a little with "nose up"
		for yn: String in ["yoke", "yoke_r"]:
			if _parts.has(yn):
				var yk: Node3D = _parts[yn]
				yk.transform.basis = (_rest_b[yn] as Basis) * Basis(Vector3.BACK, -ail * 1.6)
	elif _parts.has("yoke"):
		var y: Node3D = _parts.yoke
		y.transform.basis = (_rest_b.yoke as Basis) * Basis(Vector3.RIGHT, -elev * 0.5) * Basis(Vector3.BACK, ail * 0.6)
	# dials
	var v := net_velocity().length()
	_turn_part("needle_speed", Vector3.BACK, clampf(v / (_vs * 3.5), 0.0, 1.0) * 4.7)
	_turn_part("needle_alt", Vector3.BACK, fmod(maxf(global_position.y, 0.0) / 100.0, 1.0) * TAU)
	_turn_part("needle_rpm", Vector3.BACK, _prop_spd * 4.2)
	# doors
	if _door_t > 0.0 or _door_open > 0.001:
		_door_t = maxf(_door_t - dt, 0.0)
		_door_open = move_toward(_door_open, 1.0 if _door_t > 0.5 else 0.0, dt * 2.5)
		_turn_part("door_l", Vector3.UP, -_door_open * 1.2)
		_turn_part("door_r", Vector3.UP, _door_open * 1.2)
		_turn_part("canopy", Vector3.RIGHT, _door_open * 0.85)
	if _snd:
		_snd.update(self, dt)


var _door_open := 0.0


func _turn_part(pn: String, axis: Vector3, ang: float) -> void:
	var nd: Node3D = _parts.get(pn)
	if nd:
		nd.transform.basis = (_rest_b[pn] as Basis) * Basis(axis, ang)


func _model_at_rest() -> void:
	_prop_spd = 0.0
	_rpm = 0.0
	if _prop:
		_prop.visible = true
	if _disc:
		_disc.visible = false
	for pn: String in _parts:
		(_parts[pn] as Node3D).transform.basis = _rest_b[pn]
	_door_open = 0.0
	_door_t = 0.0
	_plant_wheels()
	if _snd:
		_snd.silence()


func _setup_audio() -> void:
	_snd = PlaneSound.new()
	_snd.name = "PlaneSound"
	add_child(_snd)
	_snd.build(self)
