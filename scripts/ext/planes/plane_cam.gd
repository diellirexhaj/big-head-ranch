class_name PlaneCam
extends RefCounted
## The camera while the local player sits in an aircraft (scenes/player/player.gd hands over to update()).
## Chase view: behind and a little above, follows climbs and dives, LEANS into turns with the plane, eases back
## behind the tail when the mouse rests. Cockpit view (V, the same key as on foot and in cars): from the
## sitter's eyes, rolls and pitches with the aircraft, the mouse looks around the cabin and out of the
## windows and drifts back to straight ahead. Works for the pilot and for riders.

const LEAN := 0.4          # how much of the bank the chase camera takes over
const IDLE_BACK := 1.0     # seconds without mouse before the view eases back
const LOOK_YAW := 2.5
const LOOK_PITCH := 1.0
const CHASE_PITCH := -0.13   # the chase view looks down this much (radians) with a resting mouse

static var _cockpit := false
static var _idle := 0.0
static var _roll := 0.0


static func _heading(b: Basis) -> float:
	var f := -b.z
	return atan2(-f.x, -f.z)


static func enter(p: Player, plane: Aircraft) -> void:
	if p == null or plane == null:
		return
	_cockpit = p.first_person
	_idle = 0.0
	_roll = 0.0
	if _cockpit:
		p._yaw = 0.0
		p._pitch = 0.0
	else:
		p._yaw = _heading(plane.global_transform.basis)
		p._pitch = CHASE_PITCH


static func release(p: Player, plane: Aircraft) -> void:
	if p == null or p.camera == null:
		return
	p.cam_root.global_basis = Basis.IDENTITY
	p.camera.rotation.z = 0.0
	if _cockpit and plane != null and is_instance_valid(plane):
		p._yaw = _heading(plane.global_transform.basis) + p._yaw
	p._pitch = clampf(p._pitch, -1.0, 0.6)
	_cockpit = false


static func update(p: Player, plane: Aircraft, delta: float) -> void:
	var cam := p.camera
	var b := plane.global_transform.basis.orthonormalized()
	var fwd := -b.z
	var heading := _heading(b)
	var spd := plane.net_velocity().length()
	if Input.get_last_mouse_velocity().length() < 5.0 and absf(Input.get_axis("look_left", "look_right")) < 0.2 and absf(Input.get_axis("look_up", "look_down")) < 0.2:
		_idle += delta
	else:
		_idle = 0.0
	if p.first_person != _cockpit:
		# V was pressed: the look angles change their meaning (world <-> relative to the cabin)
		_cockpit = p.first_person
		if _cockpit:
			p._yaw = 0.0
			p._pitch = 0.0
		else:
			p._yaw = heading
			p._pitch = CHASE_PITCH
		_idle = 0.0
	var back := 1.0 - exp(-2.4 * delta)
	if _cockpit:
		p._yaw = clampf(wrapf(p._yaw, -PI, PI), -LOOK_YAW, LOOK_YAW)
		p._pitch = clampf(p._pitch, -LOOK_PITCH, LOOK_PITCH)
		if _idle > IDLE_BACK * 2.0:
			p._yaw = lerpf(p._yaw, 0.0, back)
			p._pitch = lerpf(p._pitch, 0.0, back)
		p.cam_root.global_transform = Transform3D(b, p.rig.eye_position())
		p.cam_yaw.rotation.y = p._yaw
		p.cam_pitch.rotation.x = p._pitch
		p.spring.spring_length = 0.0
		_roll = 0.0
		cam.rotation.z = 0.0
		cam.fov = lerpf(cam.fov, Settings.fov, 1.0 - exp(-4.0 * delta))
	else:
		var flying := plane.is_flying()
		var bank := atan2(-b.x.y, b.y.y)
		var pitch := asin(clampf(fwd.y, -1.0, 1.0))
		if _idle > IDLE_BACK and spd > 2.0:
			p._yaw = lerp_angle(p._yaw, heading, back)
			p._pitch = lerpf(p._pitch, CHASE_PITCH + pitch * 0.55, back)
		var target := plane.global_position + Vector3(0, float(plane.fp.get("cam_up", 2.6)), 0)
		p.cam_root.global_basis = Basis.IDENTITY
		p.cam_root.global_position = p.cam_root.global_position.lerp(target, 1.0 - exp(-14.0 * delta))
		p.cam_yaw.rotation.y = p._yaw
		p.cam_pitch.rotation.x = p._pitch
		var arm := float(plane.fp.get("cam_arm", 12.5))
		p.spring.spring_length = lerpf(p.spring.spring_length, arm, 1.0 - exp(-6.0 * delta))
		# lean into the turn (only while it really flies, and only when looking roughly along the flight)
		var along := cos(angle_difference(p._yaw, heading))
		_roll = lerpf(_roll, (-bank * LEAN * maxf(along, 0.0)) if flying else 0.0, 1.0 - exp(-5.0 * delta))
		cam.rotation.z = _roll
		cam.fov = lerpf(cam.fov, Settings.fov + clampf((spd - 10.0) * 0.22, 0.0, 14.0), 1.0 - exp(-3.0 * delta))
	if p._pfx != null and is_instance_valid(p._pfx):
		p._pfx.set_speed(0.0)
