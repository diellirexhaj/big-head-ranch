class_name CockpitCam
extends RefCounted
## carint seat: the view from the seat (V while sitting in a car, for the driver and for passengers).
## The camera sits at the sitter's eyes and RIDES IN THE CAR: it turns and leans with it, the mouse (or the
## right stick) looks around inside, and the head sways a little against speeding up, braking and bends.
## Player._update_camera calls update() last, Player._unhandled_input hands the mouse to look().
## Only this player's own camera is touched; nothing is sent to anyone.

const YAW_MAX := 2.45          # how far the head turns to each side (radians): over the shoulder, not through the seat
const PITCH_UP := 0.85
const PITCH_DOWN := -1.05
const SWAY := 1.0              # 0 = a head of stone
const RECENTRE_AFTER := 2.2    # seconds without looking around, while moving, before the view eases back ahead
const REST_PITCH := -0.13      # the horizon at about 42 % from the top of the picture
const SEAT_FOV := 80.0         # a little wider than walking: the road ahead and the mirrors fit
const EYE_IN := 0.08           # metres from the rig's eye toward the middle of the car (away from the pillar)
const EYE_BACK := 0.06         # ... and back, where a real head sits

static var yaw := 0.0          # relative to the car, + = left
static var pitch := REST_PITCH
static var rest := REST_PITCH  # this car's resting look: down far enough that the top of the wheel is in the picture
static var _rest_car: Vehicle = null
static var active := false
static var _sway := Vector3.ZERO
static var _roll := 0.0
static var _still := 0.0


static func wants(p: Player) -> bool:
	return p != null and p.first_person and p.seat_vehicle != null and is_instance_valid(p.seat_vehicle) \
		and p.state != "ragdoll" and p.rig != null


## Mouse motion while seated in this view. True = used (the walking camera must not also turn).
static func look(p: Player, rel: Vector2) -> bool:
	if not wants(p):
		return false
	yaw = clampf(yaw - rel.x * Settings.mouse_sensitivity, -YAW_MAX, YAW_MAX)
	pitch = clampf(pitch - rel.y * Settings.mouse_sensitivity * (-1.0 if Settings.invert_y else 1.0), PITCH_DOWN, PITCH_UP)
	_still = 0.0
	return true


## Once per picture, after the usual camera code. True while the seat view is in charge.
static func update(p: Player, delta: float) -> bool:
	if not wants(p):
		if active:
			_leave(p)
		return false
	var car := p.seat_vehicle as Vehicle
	if car == null:
		return false
	if not active or _rest_car != car:
		active = true
		_rest_car = car
		rest = rest_pitch(car, eye_point(car, p.seat_index, p.rig.eye_position()), car.seat_transform(p.seat_index).basis.orthonormalized(), SEAT_FOV) if p.seat_index == 0 else REST_PITCH
		yaw = 0.0
		pitch = rest
		_sway = Vector3.ZERO
		_roll = 0.0
		_still = 0.0
	var dt := minf(delta, 0.05)
	# right stick looks around too
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not p.is_bot:
		var st := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		if st.length() > 0.05:
			yaw = clampf(yaw - st.x * dt * 2.6, -YAW_MAX, YAW_MAX)
			pitch = clampf(pitch - st.y * dt * 2.0, PITCH_DOWN, PITCH_UP)
			_still = 0.0
	# the view eases back to straight ahead when the driver just drives
	var speed := car.net_velocity().length()
	_still += dt
	if _still > RECENTRE_AFTER and speed > 3.0:
		var k := 1.0 - exp(-1.6 * dt)
		yaw = lerpf(yaw, 0.0, k)
		pitch = lerpf(pitch, rest, k)
	var seat: Transform3D = car.seat_transform(p.seat_index)
	var b := seat.basis.orthonormalized()
	# head sway: the car's own smoothed acceleration, felt in the seat
	var acc := b.inverse() * car._vis_acc
	var want := Vector3(clampf(-acc.x * 0.0032, -0.035, 0.035), clampf(-acc.y * 0.0015, -0.02, 0.02), clampf(-acc.z * 0.0036, -0.045, 0.04)) * SWAY
	_sway = _sway.lerp(want, 1.0 - exp(-5.0 * dt))
	_roll = lerpf(_roll, clampf(acc.x * 0.0022, -0.03, 0.03) * SWAY, 1.0 - exp(-4.0 * dt))
	var eye := eye_point(car, p.seat_index, p.rig.eye_position())
	var pos := eye + b * _sway
	# the same little tremble at speed as the chase view, lighter
	var fast := clampf((speed - 25.0) / 45.0, 0.0, 1.0)
	if fast > 0.0:
		var tt := Time.get_ticks_msec() / 1000.0
		pos += b * (Vector3(sin(tt * 23.0) * 0.4 + sin(tt * 37.0 + 1.1) * 0.3, sin(tt * 29.0 + 0.5) * 0.6 + sin(tt * 43.0) * 0.4, 0.0) * fast * 0.006)
	p.cam_root.global_transform = Transform3D(b, pos)
	p.cam_yaw.rotation = Vector3(0.0, yaw, 0.0)
	p.cam_pitch.rotation = Vector3(pitch, 0.0, _roll)
	p.spring.spring_length = 0.0
	# a wider view in the seat; half of the speed widening of the chase view stays
	p.camera.fov = SEAT_FOV + maxf(p.camera.fov - Settings.fov, 0.0) * 0.5
	# keep the walking camera's own angles in step, so getting out (or V) carries on looking the same way
	var fwd := -(p.cam_pitch.global_transform.basis.z)
	p._yaw = atan2(-fwd.x, -fwd.z)
	p._pitch = clampf(asin(clampf(fwd.y, -1.0, 1.0)), -1.35, 1.2)
	return true


## The resting look for a driver: tilted down so the top of the steering wheel sits low in the picture (with the
## dials over it) and the road keeps the upper part. vfov_deg = the camera's (vertical) field of view.
static func rest_pitch(car: Vehicle, eye: Vector3, seat_basis: Basis, vfov_deg: float) -> float:
	var ci: CarInterior = car.interior if car else null
	if ci == null:
		return REST_PITCH
	var top: Vector3
	if ci.wheel != null:
		top = ci.wheel.global_transform * Vector3(0.0, ci.wheel_r, 0.0)
	else:
		# no steering wheel of ours (the snowmobile keeps its own handlebars): aim at the bars and the dial pod
		var w: Array = (ci.info.get("wheel", {}) as Dictionary).get("pos", [])
		if w.size() < 3:
			return REST_PITCH
		top = ci.global_transform * Vector3(float(w[0]), float(w[1]), float(w[2]))
	var v := seat_basis.inverse() * (top - eye)
	var a := atan2(v.y, maxf(-v.z, 0.05))
	# the horizon at about 42 % from the top; tilted down a little more only when the top of the wheel would
	# fall out of the bottom of the picture (it should sit about 80 % of the way down from the middle)
	var need := a + atan(0.8 * tan(deg_to_rad(vfov_deg) * 0.5))
	return clampf(minf(REST_PITCH, need), -0.22, -0.08)


## Where the camera sits in the seat view: the rig's eyes moved a little toward the middle of the car and back
## (the rig's head sits close to the side window; there the door pillar filled half the picture).
static func eye_point(car: Vehicle, seat_i: int, rig_eye: Vector3) -> Vector3:
	var fit: Array = car.def.get("seat_fit", Vehicle.SEAT_FIT.get(car.vtype, []))
	var fx := float(fit[seat_i][0]) if seat_i >= 0 and seat_i < fit.size() else 0.0
	var inward := -signf(fx) * EYE_IN if absf(fx) > 0.15 else 0.0
	var b := car.seat_transform(seat_i).basis.orthonormalized()
	return rig_eye + b * Vector3(inward, 0.0, EYE_BACK)


static func _leave(p: Player) -> void:
	active = false
	_rest_car = null
	if p == null or p.cam_root == null:
		return
	p.cam_root.global_transform = Transform3D(Basis.IDENTITY, p.cam_root.global_position)
	p.cam_pitch.rotation = Vector3(p._pitch, 0.0, 0.0)
	p.cam_yaw.rotation = Vector3(0.0, p._yaw, 0.0)
