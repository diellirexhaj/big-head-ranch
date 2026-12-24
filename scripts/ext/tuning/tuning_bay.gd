class_name TuningBay
extends Node3D
## The gold ring inside Tinsel & Torque. Stop the car you drive on it and the tuning screen opens with a
## slow showroom camera circling the car. This node also puts the board's performance parts on every car on
## this PC (each PC moves its own cars, so each PC sets the numbers itself from the host's list), and on the
## host it forgets cars that no longer exist.

const STOP_SPEED := 1.0    # m/s: slower than this counts as "stopped"
const STOP_TIME := 0.35    # seconds the car must stand still on the ring
const ORBIT_R := 6.3
const ORBIT_H := 2.2
const ORBIT_SPEED := 0.2   # radians per second

var screen: TuningScreen = null
var car: Node3D = null
var _cam: Camera3D = null
var _armed := true
var _still := 0.0
var _angle := 0.5
var _tick := 0.0
var _forced := false   # opened by a test or screenshot: leave the mouse alone, stay open without a driver
var _hud_was := true
var _missing: Dictionary = {}
var _log_on := false          # TUNING_LOG=1 in the environment: write what this PC sees into the log (tests)
var _seen: Dictionary = {}


func _ready() -> void:
	Game.ext_changed.connect(_on_ext_changed)
	_log_on = OS.get_environment("TUNING_LOG") == "1"


func _exit_tree() -> void:
	# the world is going away (back to the menu): take the screen down without grabbing the mouse
	if screen != null:
		_forced = true
		close()


func _on_ext_changed(seat: String) -> void:
	if seat == "tuning":
		apply_all()


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.5
		apply_all()
		if _log_on:
			_log_view()
		if multiplayer.is_server():
			_host_prune()
	if screen != null:
		if not _still_valid():
			close()
			return
		_angle += ORBIT_SPEED * delta
		_place_cam()
		return
	_watch(delta)


## Stronger brakes: while the driver on this PC brakes, a car with tuned brakes gets extra stopping force
## (only for wheels that touch the ground). Stock brakes are mass x 9 in the car code; this adds the bought share.
func _physics_process(_delta: float) -> void:
	var p := _local_player()
	if p == null:
		return
	var v := p.get("seat_vehicle") as RigidBody3D
	if v == null or not is_instance_valid(v) or not ("def" in v) or not ("wheels" in v) or not v.has_method("is_driver_local"):
		return
	var f := brake_assist(v)
	if f != Vector3.ZERO and v.is_driver_local():
		v.apply_central_force(f)


## The extra braking force for this car right now (zero when not braking, in the air or stock).
static func brake_assist(v: RigidBody3D) -> Vector3:
	var mult := float((v.get("def") as Dictionary).get("_tun_brake", 1.0))
	var pedal := float(v.get("brake"))
	if mult <= 1.0 or pedal <= 0.0:
		return Vector3.ZERO
	var fwd := -v.global_basis.z
	if v.linear_velocity.dot(fwd) <= 1.0:
		return Vector3.ZERO
	var grounded := 0
	for w: Dictionary in v.get("wheels"):
		if bool(w.get("grounded", false)):
			grounded += 1
	return -fwd * v.mass * 9.0 * pedal * (mult - 1.0) * float(grounded) / 4.0


# ------------------------------------------------------------------------------ performance parts
## Put the board's performance parts on every car that is on this PC.
func apply_all() -> void:
	for v in get_tree().get_nodes_in_group("vehicles"):
		apply_car(v)


## One car: if its handling sheet does not carry the parts the board lists, rebuild the sheet.
static func apply_car(v: Node) -> void:
	if not (v is RigidBody3D) or not v.has_method("apply_upgrades") or not ("def" in v) or not ("vtype" in v):
		return
	if not Defs.VEHICLES.has(v.vtype):
		return
	var d: Dictionary = v.def
	var want := TuningExt.perf_sig(String(v.name))
	var have := String(d.get("_tun", ""))
	if want == have:
		return
	if have != "" or d.is_read_only():
		# a fresh sheet from the game's own code (stock + the older upgrades), never the shared stock list
		v.apply_upgrades(v.upgrades)
		d = v.def
	if want != "":
		TuningExt.apply_perf(d, TuningExt.cars.get(String(v.name), {}))
		d["_tun"] = want
	(v as RigidBody3D).mass = float(d.get("mass", (v as RigidBody3D).mass))


## Test help: one log line per car whenever what this PC sees of it changes.
func _log_view() -> void:
	for v in get_tree().get_nodes_in_group("vehicles"):
		if not (v is RigidBody3D) or not ("def" in v) or not ("upgrades" in v) or not ("color" in v):
			continue
		var n := String(v.name)
		var s := "%s paint=#%s up=%s parts=%s engine=%.0f mass=%.0f" % [n, (v.color as Color).to_html(false), str(v.upgrades),
				TuningExt.perf_sig(n), float(v.def.get("engine", 0.0)), (v as RigidBody3D).mass]
		if String(_seen.get(n, "")) != s:
			_seen[n] = s
			print("[tuning] sees ", s)


## Host: a car on the list that has been gone for a few seconds (sold, replaced) loses its entry.
func _host_prune() -> void:
	var due := false
	for vname in TuningExt.cars:
		if Game._vehicle_exists(String(vname)):
			_missing.erase(vname)
		else:
			_missing[vname] = int(_missing.get(vname, 0)) + 1
			if int(_missing[vname]) >= 8:
				due = true
	if due and TuningExt.prune():
		_missing.clear()
		Game.ext_sync("tuning")


# ------------------------------------------------------------------------------ the ring
func _local_player() -> Node3D:
	return get_tree().get_first_node_in_group("local_player") as Node3D


## Waits for the local driver to stop on the ring, then opens the screen.
func _watch(delta: float) -> void:
	if Settings.cl_shot != "" or DisplayServer.get_name() == "headless":
		return
	var p := _local_player()
	if p == null or p.get("is_bot") == true:
		_still = 0.0
		return
	var v := p.get("seat_vehicle") as Node3D
	if v == null or not is_instance_valid(v) or not v.has_method("is_driver_local") or not v.is_driver_local():
		_armed = true
		_still = 0.0
		return
	var dist := Vector2(v.global_position.x, v.global_position.z).distance_to(TuningExt.pad_world())   # --- rh1 seat ---
	if dist > TuningExt.PAD_R + 1.2:
		_armed = true
	if not _armed or dist > TuningExt.PAD_R - 0.9 or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_still = 0.0
		return
	var speed := (v as RigidBody3D).linear_velocity.length() if v is RigidBody3D else 0.0
	_still = _still + delta if speed < STOP_SPEED else 0.0
	if _still >= STOP_TIME:
		open(v)


func _still_valid() -> bool:
	if car == null or not is_instance_valid(car) or not car.is_inside_tree():
		return false
	if _forced:
		return true
	var p := _local_player()
	return p != null and p.get("seat_vehicle") == car


## Open the tuning screen for this car. forced = for tests and screenshots.
func open(v: Node3D, forced: bool = false) -> void:
	if screen != null or v == null:
		return
	car = v
	_forced = forced
	_still = 0.0
	_armed = false
	_cam = Camera3D.new()
	_cam.fov = 66.0
	_cam.near = 0.1
	add_child(_cam)
	var main := get_tree().current_scene
	if main and main.has_method("_attach_fx"):
		main._attach_fx(_cam)
	_angle = 0.5
	_place_cam()
	_cam.make_current()
	_hint(false)
	screen = TuningScreen.new()
	screen.bay = self
	screen.car = v
	get_tree().root.add_child(screen)
	if not forced:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var gui := get_tree().get_first_node_in_group("game_ui")
	if gui and gui.get("hud") is Control:
		_hud_was = (gui.hud as Control).visible
		(gui.hud as Control).visible = false


## Close the screen: anything that was only tried on (not paid) comes off again.
func close() -> void:
	if screen == null:
		return
	screen.queue_free()
	screen = null
	_hint(true)
	if _cam and is_instance_valid(_cam):
		_cam.queue_free()
	_cam = null
	if car and is_instance_valid(car):
		show_paid_paint(car)
	car = null
	var gui := get_tree().get_first_node_in_group("game_ui") if is_inside_tree() else null
	if gui and gui.get("hud") is Control:
		(gui.hud as Control).visible = _hud_was
	if _forced:
		return
	var p := _local_player()
	if p and p.get("camera") is Camera3D and is_instance_valid(p.camera):
		(p.camera as Camera3D).make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Paint the car in the colour that is really paid for (the host's list).
static func show_paid_paint(v: Node3D) -> void:
	var col := String(TuningExt.row_of(String(v.name)).get("color", ""))
	if Color.html_is_valid(col) and v.has_method("set_paint"):
		v.set_paint(Color(col))


func _place_cam() -> void:
	if _cam == null or car == null or not is_instance_valid(car):
		return
	var h := MapBuilder.height(TuningExt.PAD.x, TuningExt.PAD.y) + TuningGarage.FLOOR_UP
	var pad := Vector3(TuningExt.PAD.x, h, TuningExt.PAD.y)
	if MapPlan.rehoused("tuning"):   # --- rh1 seat --- the ring on its pad
		pad = MapPlan.from_today("tuning", Vector3(TuningExt.PAD.x, TuningGarage.FLOOR_UP, TuningExt.PAD.y))
		h = pad.y
	var cp := Vector3(car.global_position.x, h, car.global_position.z)
	# circle around the point half-way between the ring and the car, so the camera never leaves the hall
	var mid := pad.lerp(cp, 0.5)
	_cam.global_position = mid + Vector3(cos(_angle) * ORBIT_R, ORBIT_H, sin(_angle) * ORBIT_R)
	_cam.look_at(cp + Vector3(0, 0.75, 0), Vector3.UP)
	if not _cam.current:
		_cam.make_current()


## The floating "stop on the gold ring" text is hidden while the screen is open.
func _hint(on: bool) -> void:
	var l := get_parent().get_node_or_null("TuningGarage/PadHint") as Node3D if get_parent() else null
	if l:
		l.visible = on
