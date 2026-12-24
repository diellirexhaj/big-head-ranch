class_name HaulTrailer
extends Vehicle
## Haul seat: a trailer (docs/full/GAME_DESIGN.md 12.3). A Vehicle in the game's lists (Game.vehicles rows of type
## "trailer_*", saved and sent like cars, its bed carries items and animals like a pickup bed) but with no engine,
## no wheels of its own and no free physics: a kinematic body that hangs on the tow ball of a car.
##   Pulled forward it follows the ball like a wagon on a rail (the axle trails the ball); backed up it
##   straightens out behind the car the further it goes; its angle to the car never passes 60 degrees, so it
##   can neither flip nor jackknife. It works out its place every drawn picture from the car AS SHOWN on this PC,
##   so it stays on the ball on every PC without any messages of its own; when the driver stops, his PC tells the
##   host its angle (haul_phi) and the friends' copies settle on exactly that.
##   Unhitched it rests: no process, no physics, nothing per picture.

const REV_STRAIGHT := 3.5     # backing up this many metres takes about two thirds of the angle out
const SNAP_TIME := 0.6        # hitching pulls the trailer onto the ball over this long
const HINT_RATE := 4.0        # a friend's copy turns towards the driver's angle this fast once the car stands
const RAMP_SPEED := 170.0     # degrees per second
const STOP_SEND := 0.45       # the driver's PC tells its angle after the car stood this long

var tow: Vehicle = null       # the car it hangs on (null = parked)
var phi_hint := NAN           # the driver's angle (trailer yaw minus car yaw) when he last stopped
var ramp_down := false
var _ldef: Dictionary = {}
var _coupler := Vector3.ZERO  # body space
var _len := 3.7               # coupler to axle, flat
var _ball := Vector3.ZERO     # on the car, body space
var _yaw := 0.0
var _axle := Vector2.ZERO
var _pitch := 0.0
var _roll := 0.0
var _h_prev := Vector3.INF
var _cyaw_prev := 0.0
var _settled := false
var _f_frame := -1
var _snap_t := 0.0
var _snap_from := Transform3D.IDENTITY
var _stand_t := 0.0
var _sent := true
var _ramp_node: Node3D = null
var _ramp_base := Basis.IDENTITY
var _ramp_deg := 0.0
var _guide: MultiMeshInstance3D = null
var _wake: Timer = null
var _fresh := true             # not yet hung on anything since it was made
var _ramp_asked := false
var _hint_at := -1            # msec when the driver's angle last changed on this PC
var _still_since := 0         # msec when the car last stopped (0 = standing since this node was made)


func setup(vname: String, type: String, col: Color, xform: Transform3D, _fuel_level: float) -> void:
	name = vname
	vtype = type
	def = HaulDefs.vehicle_def(type)
	_ldef = HaulDefs.TRAILERS.get(type, HaulDefs.TRAILERS.trailer_stock)
	color = col
	fuel = 1.0
	mass = 900.0
	collision_layer = 4
	collision_mask = 0
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	can_sleep = true
	_coupler = HaulDefs.coupler(type)
	_len = absf(_coupler.z)
	_build_trailer()
	var pose := HaulExt.park_pose(vname, xform)
	global_transform = pose
	_yaw = _yaw_of(pose.basis)
	_axle = Vector2(pose.origin.x, pose.origin.z)
	add_to_group("vehicles")
	add_to_group("interactable")
	add_to_group("haul_trailers")
	set_multiplayer_authority(1)
	interact_radius = maxf(4.2, _len + 0.9)
	set_physics_process(false)
	set_process(false)
	# two spots of their own, so the car right in front never takes the E: the hook and the tail (ramp)
	var hook := Interactable.make(self, global_position, 1.8, func(p: Node) -> String: return HaulExt.hook_prompt(self, p as Player),
		func(p: Node) -> void: HaulExt.hook_use(self, p as Player), "HaulHook")
	hook.position = _coupler + Vector3(0, 0.4, 0)
	var tail := Interactable.make(self, global_position, 2.2, func(p: Node) -> String: return HaulExt.tail_prompt(self, p as Player),
		func(p: Node) -> void: HaulExt.tail_use(self, p as Player), "HaulTail")
	tail.position = Vector3(0, 0.8, float(_ldef.get("len", 6.0)) - _len + 0.6)
	if not HaulExt.park.has(vname):
		_settle.call_deferred()


func _build_trailer() -> void:
	mscale = 1.0
	model = Toon.model(String(def.model))
	if model == null:
		model = _box_model()
	model.rotation.y = PI
	add_child(model)
	Toon.apply(model, 0.0)
	_ramp_node = model.find_child("ramp", true, false) as Node3D
	if _ramp_node:
		_ramp_base = _ramp_node.transform.basis
	var box: Array = _ldef.box
	var c: Vector3 = box[0]
	var s: Vector3 = box[1]
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = s
	cs.shape = bs
	cs.position = Vector3(-c.x, c.y, -c.z)
	add_child(cs)
	_half_w = s.x * 0.5
	_length = s.z
	wheel_radius = 0.34
	cargo_root = Node3D.new()
	cargo_root.name = "Cargo"
	model.add_child(cargo_root)
	cargo_root.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO).affine_inverse()


## No model file yet: a plain trailer of boxes in the right size (model space: tongue to +Z).
func _box_model() -> Node3D:
	var root := Node3D.new()
	var bed: Dictionary = _ldef.bed
	var size: Vector2 = bed.size
	var deck_y: float = (bed.pos as Vector3).y
	var steel := Color("#5d646b")
	var wood := Color("#8a6040")
	Props.box(Vector3(size.x + 0.2, 0.12, size.y + 0.3), wood if bool(bed.get("deck", false)) else steel, Vector3(0, deck_y - 0.06, 0), root, 0.0)
	if not bool(bed.get("deck", false)):
		for sx: float in [-1.0, 1.0]:
			for y: float in [0.35, 0.75, 1.15]:
				Props.box(Vector3(0.05, 0.16, size.y + 0.3), Color("#a7adb3"), Vector3(sx * (size.x * 0.5 + 0.08), deck_y + y, 0), root, 0.0)
		Props.box(Vector3(size.x + 0.2, 1.3, 0.08), Color("#4f7a4a"), Vector3(0, deck_y + 0.65, size.y * 0.5 + 0.15), root, 0.0)
	var ramp := Node3D.new()
	ramp.name = "ramp"
	root.add_child(ramp)
	ramp.position = Vector3(0, deck_y, -size.y * 0.5 - 0.15)
	Props.box(Vector3(size.x, 1.3 if not bool(bed.get("deck", false)) else 0.9, 0.06), wood, Vector3(0, 0.6, 0), ramp, 0.0)
	for sx: float in [-1.0, 1.0]:
		var w := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.34
		cm.bottom_radius = 0.34
		cm.height = 0.22
		w.mesh = cm
		w.rotation.z = PI * 0.5
		w.position = Vector3(sx * (size.x * 0.5 + 0.2), 0.34, 0)
		w.material_override = Toon.mat(Color(0.14, 0.14, 0.16), 0.0)
		root.add_child(w)
	var h: Vector3 = _ldef.hitch
	Props.box(Vector3(0.12, 0.12, h.z - size.y * 0.5), steel, Vector3(0, h.y, (h.z + size.y * 0.5) * 0.5), root, 0.0)
	return root


static func _yaw_of(b: Basis) -> float:
	var f := -b.z
	return atan2(-f.x, -f.z)


## Parked: stand on the ground right under where it is (a saved y can be a little high).
func _settle() -> void:
	if not is_inside_tree() or tow != null:
		return
	var o := global_position
	global_position = Vector3(o.x, _ground_y(Vector2(o.x, o.z), o.y + 2.0), o.z)


func _ground_y(at: Vector2, from_y: float) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, from_y, at.y), Vector3(at.x, from_y - 12.0, at.y), 1)
	q.exclude = [get_rid()] if tow == null else [get_rid(), tow.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		_gnormal = Vector3.UP
		_gy = MapBuilder.height(at.x, at.y)
	else:
		_gnormal = hit.normal
		_gy = float((hit.position as Vector3).y)
	return _gy


var _gnormal := Vector3.UP
var _gy := 0.0


# ------------------------------------------------------------------ on the hook
## Every PC: hang it on this car (null = take it off and let it rest where it stands).
func hang_on(car: Vehicle, hint: float) -> void:
	if not (is_nan(hint) and is_nan(phi_hint)) and hint != phi_hint:
		_hint_at = Time.get_ticks_msec()
	phi_hint = hint
	if car == tow:
		_settled = false
		_fresh = false
		if car != null:
			_wake_up()
		return
	if tow != null and is_instance_valid(tow):
		remove_collision_exception_with(tow)
		tow.remove_collision_exception_with(self)
	tow = car
	_h_prev = Vector3.INF
	_settled = false
	_sent = true
	if tow == null:
		_fresh = false
		_show_guide(false)
		_settle()
		_check_process()
		return
	add_collision_exception_with(tow)
	tow.add_collision_exception_with(self)
	_ball = HaulDefs.ball(tow)
	_yaw = _yaw_of(global_transform.basis)
	_axle = Vector2(global_position.x, global_position.z)
	_snap_from = global_transform
	_snap_t = SNAP_TIME
	if _fresh:
		# made just now on the hook (a late joiner, a load): straight to its place at the driver's angle
		_snap_t = 0.0
		var cy := _yaw_of(tow.global_transform.basis)
		_yaw = cy + (clampf(hint, -HaulDefs.TOW_MAX_ANGLE, HaulDefs.TOW_MAX_ANGLE) if not is_nan(hint) else 0.0)
		var h := tow.global_transform * _ball
		_axle = Vector2(h.x, h.z) - Vector2(-sin(_yaw), -cos(_yaw)) * _len
	_fresh = false
	_wake_up()


func _wake_up() -> void:
	if _wake:
		_wake.stop()
	set_process(true)


func _check_process() -> void:
	var busy := tow != null or not is_equal_approx(_ramp_deg, _ramp_want())
	set_process(busy)


## Where it stands now: [x, y, z, yaw, pitch, roll] (the host saves it as the parked pose).
func pose() -> Array:
	var e := global_transform.basis.get_euler(EULER_ORDER_YXZ)
	var o := global_position
	return [snappedf(o.x, 0.001), snappedf(o.y, 0.001), snappedf(o.z, 0.001), snappedf(e.y, 0.0001), snappedf(e.x, 0.0001), snappedf(e.z, 0.0001)]


## The angle of the trailer to its car (radians, + = trailer turned left of the car).
func phi() -> float:
	if tow == null:
		return 0.0
	return angle_difference(_yaw_of(tow.global_transform.basis), _yaw)


func coupler_world() -> Vector3:
	return global_transform * _coupler


func _net_frame() -> void:
	_follow()


func _physics_process(_delta: float) -> void:
	pass


func _process(delta: float) -> void:
	_follow()
	_ramp_step(delta)
	if tow == null:
		_check_process()
	elif _settled and tow.is_idle() and is_equal_approx(_ramp_deg, _ramp_want()):
		# car and trailer both stand: nothing per picture until the car moves again (a slow look 4x a second)
		set_process(false)
		if _wake == null:
			_wake = Timer.new()
			_wake.wait_time = 0.25
			_wake.timeout.connect(_on_wake)
			add_child(_wake)
		_wake.start()


func _on_wake() -> void:
	if tow == null or not is_instance_valid(tow):
		_wake.stop()
		return
	if not tow.is_idle() or not _settled:
		_wake_up()


func _is_driver_pc() -> bool:
	return tow != null and Game.driver_of(String(tow.name)) == Net.my_id() and Game.driver_of(String(tow.name)) != 0


## The rail rule, on the flat (also used by the unit tests): the trailer's new heading from its old heading, its
## axle, the ball, the car's heading and how far the ball went forward (+) or back (-) since the last picture.
static func step(yaw: float, axle: Vector2, ball: Vector2, cyaw: float, moved: float) -> float:
	if moved >= 0.0:
		var d := ball - axle
		if d.length() > 0.02:
			yaw = atan2(-d.x, -d.y)
	else:
		yaw = cyaw + angle_difference(cyaw, yaw) * exp(moved / REV_STRAIGHT)
	return cyaw + clampf(angle_difference(cyaw, yaw), -HaulDefs.TOW_MAX_ANGLE, HaulDefs.TOW_MAX_ANGLE)


func _follow() -> void:
	var f := Engine.get_process_frames()
	if f == _f_frame:
		return
	_f_frame = f
	if tow == null:
		return
	if not is_instance_valid(tow) or not tow.is_inside_tree():
		return
	tow._net_frame()
	var cxf := tow.global_transform
	var h := cxf * _ball
	var cyaw := _yaw_of(cxf.basis)
	if _h_prev != Vector3.INF and h.distance_to(_h_prev) > 8.0:
		# the car was put somewhere else at once (towed home, reset, moved by a test): the trailer comes along straight
		_yaw = cyaw
		_axle = Vector2(h.x, h.z) - Vector2(-sin(cyaw), -cos(cyaw)) * _len
		_h_prev = Vector3.INF
		_snap_t = 0.0
	# standing: the ball moved less than 2 mm since the trailer was last placed (a parked car on its springs
	# still trembles a little on the driver's own PC)
	var still := _h_prev != Vector3.INF and h.distance_squared_to(_h_prev) < 4e-6 and absf(angle_difference(_cyaw_prev, cyaw)) < 0.0005
	var driver := _is_driver_pc()
	if still:
		_stand_t += get_process_delta_time()
		if driver and not _sent and _stand_t >= STOP_SEND:
			_sent = true
			Game.request("haul_phi", [String(name), phi()])
	else:
		_stand_t = 0.0
		_sent = false
		if driver and ramp_down and not _ramp_asked:
			_ramp_asked = true   # setting off with the ramp down: it folds up (asked once)
			Game.request("haul_ramp_up", [String(name)])
		_still_since = Time.get_ticks_msec() + 1
	# the driver's angle counts on a friend's PC only once the car stands and the angle came after it stopped
	var use_hint := still and not driver and not is_nan(phi_hint) and _hint_at >= _still_since
	if still and _settled and _snap_t <= 0.0 and not (use_hint and absf(angle_difference(phi(), phi_hint)) > 0.0005):
		return
	var moved := 0.0 if _h_prev == Vector3.INF else (h - _h_prev).dot(-cxf.basis.z)
	var yaw := step(_yaw, _axle, Vector2(h.x, h.z), cyaw, moved)
	var ph := angle_difference(cyaw, yaw)
	if use_hint:
		ph = lerp_angle(ph, phi_hint, minf(1.0, HINT_RATE * get_process_delta_time()))
		if absf(angle_difference(ph, phi_hint)) < 0.0005:
			ph = phi_hint
	ph = clampf(ph, -HaulDefs.TOW_MAX_ANGLE, HaulDefs.TOW_MAX_ANGLE)
	yaw = cyaw + ph
	_yaw = yaw
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	_axle = Vector2(h.x, h.z) - fwd * _len
	# the ground under the axle: the ray's hit when it is the ground (or a deck at the car's level, a bridge);
	# a fence, a crate or a roof under it does not tip the trailer
	var terr := MapBuilder.height(_axle.x, _axle.y)
	var gy := _ground_y(_axle, h.y + 2.0)
	if absf(gy - terr) > 0.5 and not (gy > h.y - 1.3 and gy < h.y + 0.1):
		gy = terr
	if gy > h.y + 1.0 or gy < h.y - 4.0:
		gy = h.y - _coupler.y   # a hole or a cliff under the axle: keep it level with the ball
	var side := Vector2(cos(yaw), -sin(yaw)) * 1.0
	var hl := MapBuilder.height(_axle.x - side.x, _axle.y - side.y)
	var hr := MapBuilder.height(_axle.x + side.x, _axle.y + side.y)
	# pitch about the axle so the coupler sits on the ball; roll with the ground under the axle
	var r := Vector2(_coupler.y, _len).length()
	var alpha := atan2(_coupler.y, _len)
	var want_pitch := clampf(asin(clampf((h.y - gy) / r, -1.0, 1.0)) - alpha, -0.45, 0.45)
	var want_roll := clampf(atan2(hr - hl, 2.0), -0.25, 0.25) if absf(gy - terr) < 0.5 else 0.0
	var k := 1.0 if _h_prev == Vector3.INF else minf(1.0, 14.0 * get_process_delta_time())
	_pitch = lerpf(_pitch, want_pitch, k)
	_roll = lerpf(_roll, want_roll, k)
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _roll)
	var xf := Transform3D(b, h - b * _coupler)
	if _snap_t > 0.0:
		_snap_t = maxf(0.0, _snap_t - get_process_delta_time())
		var t := 1.0 - _snap_t / SNAP_TIME
		xf = _snap_from.interpolate_with(xf, t * t * (3.0 - 2.0 * t))
	global_transform = xf
	_h_prev = h
	_cyaw_prev = cyaw
	_settled = still and (not use_hint or absf(angle_difference(ph, phi_hint)) < 0.0005) and _snap_t <= 0.0
	_show_guide(driver and moved < -0.0005)


# ------------------------------------------------------------------ the ramp
func _ramp_want() -> float:
	return float(_ldef.get("ramp", -104.0)) if ramp_down else 0.0


func set_ramp(down: bool, instant: bool = false) -> void:
	if down != ramp_down:
		_ramp_asked = false
	ramp_down = down
	if instant:
		_ramp_deg = _ramp_want()
		_apply_ramp()
	_check_process()


func _ramp_step(delta: float) -> void:
	var want := _ramp_want()
	if is_equal_approx(_ramp_deg, want):
		return
	_ramp_deg = move_toward(_ramp_deg, want, RAMP_SPEED * delta)
	_apply_ramp()


func _apply_ramp() -> void:
	if _ramp_node:
		_ramp_node.transform.basis = _ramp_base * Basis(Vector3.RIGHT, deg_to_rad(_ramp_deg))


## The tail of the trailer on the ground (where the ramp's foot lands), world space.
func tail_world() -> Vector3:
	return global_transform * Vector3(0, 0, float(_ldef.get("len", 7.7)) - _len + 0.3)


# ------------------------------------------------------------------ backing up: dots where the tail goes
func _show_guide(on: bool) -> void:
	if not on:
		if _guide:
			_guide.visible = false
		return
	if _guide == null:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var disc := CylinderMesh.new()
		disc.top_radius = 0.16
		disc.bottom_radius = 0.16
		disc.height = 0.02
		disc.radial_segments = 10
		disc.rings = 1
		mm.mesh = disc
		mm.instance_count = 7
		_guide = MultiMeshInstance3D.new()
		_guide.multimesh = mm
		_guide.material_override = Toon.mat(Color("#e8c25a"), 0.0, 0.6)
		_guide.top_level = true
		_guide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_guide)
	_guide.visible = true
	_guide.global_transform = Transform3D.IDENTITY
	var tail := tail_world()
	var back := global_transform.basis.z
	back.y = 0.0
	back = back.normalized()
	for i in 7:
		var p := tail + back * (1.2 + float(i) * 1.3)
		p.y = _gy + 0.04
		_guide.multimesh.set_instance_transform(i, Transform3D(Basis(), p))


# ------------------------------------------------------------------ what a Vehicle offers that a trailer does not
func get_prompt(p: Node) -> String:
	return HaulExt.trailer_prompt(self, p as Player)


func interact(p: Node) -> void:
	HaulExt.trailer_use(self, p as Player)


func driver_prompt() -> String:
	return ""


func on_seats_changed() -> void:
	pass


func set_paint(c: Color) -> void:
	color = c


func apply_upgrades(_up: Dictionary) -> void:
	pass


func half_length() -> float:
	return _length * 0.5


func is_idle() -> bool:
	return tow == null


func net_velocity() -> Vector3:
	return tow.net_velocity() if tow != null and is_instance_valid(tow) else Vector3.ZERO


func seat_transform(_i: int) -> Transform3D:
	return global_transform


func set_cargo_visual(_n: int, _crates: Array = []) -> void:
	pass


func _exit_tree() -> void:
	if tow != null and is_instance_valid(tow):
		tow.remove_collision_exception_with(self)
