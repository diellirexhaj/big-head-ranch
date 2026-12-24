class_name VehicleLab
extends Node3D
## Dev tool (`--shot vlab`): a test track floating high above the map. Every vehicle type gets its
## own lane; scripted inputs run the same course on all of them at once (launch, top speed, brakes,
## full-lock turn, handbrake drift, burnout + launch, kerb climb, parked-car crash, wall crash,
## flip-back) and print one [vlab] line per car per test. Also photographs every body with full
## garage kits and a full load of crates.

const ORIGIN := Vector3(0, 400, 1200)
const LANE := 40.0
const TYPES := ["puddle", "bramble", "comet", "zephyr", "hauler", "snowdrift", "flatbed", "tumbleweed", "gizmo", "frosty", "sled", "woolly", "jamboree", "rallycar", "driftcar", "dragcar"]
const KERB_Z := 40.0      # kerb (sidewalk step) starts this far behind the start line (+Z)
const PARKED_Z := 95.0    # a parked car
const WALL_Z := 150.0     # a concrete wall

var cars: Array = []
var main: Node
var cam: Camera3D
var probe: Array = []     # per car: {max_v, min_up, max_vy, max_av, t50, start}
var phase_t := 0.0
var _sampling := false
var trace := ""
const TRACE_TYPES := ["comet", "zephyr", "gizmo"]


func _lane_x(i: int) -> float:
	return ORIGIN.x + float(i) * LANE


func build() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.set_meta("surface", "asphalt")
	add_child(body)
	var w := LANE * TYPES.size() + 80.0
	_box(body, Vector3(w, 1.0, 900.0), Vector3(ORIGIN.x + LANE * (TYPES.size() - 1) * 0.5, ORIGIN.y - 0.5, ORIGIN.z - 250.0), Color(0.36, 0.37, 0.42))
	for i in TYPES.size():
		var x := _lane_x(i)
		# kerb: a 0.18 m step up onto a 12 m deep sidewalk
		_box(body, Vector3(14.0, 0.18, 12.0), Vector3(x, ORIGIN.y + 0.09, ORIGIN.z + KERB_Z + 6.0), Color(0.75, 0.75, 0.78))
		# wall
		_box(body, Vector3(16.0, 3.0, 1.0), Vector3(x, ORIGIN.y + 1.5, ORIGIN.z + WALL_Z), Color(0.7, 0.55, 0.45))
		# lane line
		var line := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(0.3, 500.0)
		line.mesh = pm
		line.material_override = Toon.mat(Color(0.95, 0.8, 0.2), 0.0)
		line.position = Vector3(x + LANE * 0.5, ORIGIN.y + 0.02, ORIGIN.z - 200.0)
		add_child(line)
	cam = Camera3D.new()
	cam.far = 900.0
	add_child(cam)


func _box(parent: Node3D, size: Vector3, pos: Vector3, col: Color) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	parent.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Toon.mat(col, 0.0)
	mi.position = pos
	parent.add_child(mi)


func spawn_cars() -> void:
	for i in TYPES.size():
		var car := Vehicle.new()
		add_child(car)
		car.setup("LAB_%s" % TYPES[i], TYPES[i], Color("#c0392b"), _start_xf(i, 0.0, false), 1.0)
		cars.append(car)
		probe.append({})


func _start_xf(i: int, dz: float, facing_back: bool) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI if facing_back else 0.0), Vector3(_lane_x(i), ORIGIN.y + 1.2, ORIGIN.z + dz))


func _teleport(i: int, dz: float, facing_back: bool, speed: float = 0.0) -> void:
	var car: Vehicle = cars[i]
	car.global_transform = _start_xf(i, dz, facing_back)
	car.linear_velocity = -car.global_transform.basis.z * speed
	car.angular_velocity = Vector3.ZERO
	car.sleeping = false


func _input_all(d: Dictionary) -> void:
	for c in cars:
		(c as Vehicle).test_input = d.duplicate()


func _reset_probe() -> void:
	phase_t = 0.0
	for i in cars.size():
		var c: Vehicle = cars[i]
		probe[i] = {"max_v": 0.0, "min_up": 1.0, "max_vy": 0.0, "max_av": 0.0, "t50": -1.0, "start": c.global_position, "max_drift": 0.0, "burn": false, "far": 0.0}


func _physics_process(delta: float) -> void:
	if not _sampling:
		return
	phase_t += delta
	for i in cars.size():
		var c: Vehicle = cars[i]
		var pr: Dictionary = probe[i]
		var v := c.linear_velocity.length()
		pr.max_v = maxf(pr.max_v, v)
		pr.min_up = minf(pr.min_up, c.global_transform.basis.y.dot(Vector3.UP))
		pr.max_vy = maxf(pr.max_vy, c.linear_velocity.y)
		pr.max_av = maxf(pr.max_av, c.angular_velocity.length())
		pr.max_drift = maxf(pr.max_drift, c.drift_amount)
		pr.far = maxf(pr.far, c.global_position.distance_to(pr.start))
		pr.burn = pr.burn or c.is_burnout
		if pr.t50 < 0.0 and v * 3.6 >= 50.0:
			pr.t50 = phase_t
		if trace != "" and c.vtype in TRACE_TYPES and fmod(phase_t, 0.25) < delta:
			var lv := c.global_transform.basis.inverse() * c.linear_velocity
			print("[trace] %s %-8s t=%.2f fwd=%.1f lat=%.1f yaw=%.2f steer=%.2f thr=%.2f drift=%.2f slip_r=%.2f grounded=%d" % [trace, c.vtype, phase_t, -lv.z, lv.x, c.angular_velocity.y, c.steer, c.throttle, c.drift_amount, float(c.wheels[2].slip), c.wheels.filter(func(w: Dictionary) -> bool: return w.grounded).size()])


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _log(test: String, i: int, extra: String) -> void:
	var c: Vehicle = cars[i]
	var pr: Dictionary = probe[i]
	print("[vlab] %-9s %-10s up_end=%.2f min_up=%.2f max_vy=%.1f max_av=%.1f %s" % [test, c.vtype, c.global_transform.basis.y.dot(Vector3.UP), pr.min_up, pr.max_vy, pr.max_av, extra])


func run_physics() -> void:
	_reset_probe()
	_sampling = true
	# settle
	_input_all({})
	await _wait(1.5)
	# 1. launch + top speed (10 s full throttle), then brakes
	_reset_probe()
	_input_all({"t": 1.0})
	await _wait(10.0)
	for i in cars.size():
		_log("accel", i, "t50=%.1fs top=%.0fkmh (def %.0f)" % [probe[i].t50, cars[i].linear_velocity.length() * 3.6, float(Defs.VEHICLES[TYPES[i]].top_speed) * 3.6])
	_reset_probe()
	_input_all({"b": 1.0})
	await _wait(6.0)
	for i in cars.size():
		var d: float = probe[i].far  # the farthest point reached (holding the brake at rest backs the car up again)
		_log("brake", i, "stop_dist=%.0fm speed_end=%.1f" % [d, cars[i].linear_velocity.length()])
	# 2. full-lock turn at speed
	for i in cars.size():
		_teleport(i, -20.0, false, 0.0)
	_input_all({"t": 1.0})
	await _wait(4.0)
	_reset_probe()
	trace = "turn"
	_input_all({"t": 1.0, "s": 1.0})
	await _wait(4.0)
	trace = ""
	for i in cars.size():
		_log("turn", i, "speed=%.0fkmh yaw_rate=%.2f" % [cars[i].linear_velocity.length() * 3.6, absf(cars[i].angular_velocity.y)])
	# 3. handbrake drift: accelerate, yank handbrake + steer, release and drive out
	_input_all({})
	await _wait(0.2)
	for i in cars.size():
		_teleport(i, -20.0, false, 0.0)
	_input_all({"t": 1.0})
	await _wait(4.0)
	_reset_probe()
	trace = "hb"
	_input_all({"t": 1.0, "s": 1.0, "hb": true})
	await _wait(1.2)
	_input_all({"t": 1.0})
	await _wait(2.0)
	trace = ""
	for i in cars.size():
		_log("handbrake", i, "max_drift=%.2f speed_end=%.0fkmh" % [probe[i].max_drift, cars[i].linear_velocity.length() * 3.6])
	# 4. burnout: W+S from standstill, then let go of S
	for i in cars.size():
		_teleport(i, -20.0, false, 0.0)
	_input_all({"b": 1.0})
	await _wait(1.0)
	_reset_probe()
	_input_all({"t": 1.0, "b": 1.0})
	await _wait(2.5)
	var burn_pos: Array = []
	for i in cars.size():
		burn_pos.append(cars[i].global_position)
	_input_all({"t": 1.0})
	await _wait(1.0)
	for i in cars.size():
		_log("burnout", i, "burn=%s creep=%.1fm launch=%.0fkmh" % [probe[i].burn, (burn_pos[i] as Vector3).distance_to(probe[i].start), cars[i].linear_velocity.length() * 3.6])
	# 5. kerb: roll into a 0.18 m step at ~12 km/h, light throttle
	for i in cars.size():
		_teleport(i, KERB_Z - 9.0, true, 3.3)
	_reset_probe()
	_input_all({"t": 0.35})
	await _wait(6.0)
	for i in cars.size():
		var z: float = cars[i].global_position.z - ORIGIN.z
		_log("kerb", i, "climbed=%s z=%.1f speed=%.0fkmh" % [z > KERB_Z + 2.0, z, cars[i].linear_velocity.length() * 3.6])
	# 6. crash into a parked car at speed
	var parked: Array = []
	for i in cars.size():
		var pc := Vehicle.new()
		add_child(pc)
		pc.setup("LAB_parked_%d" % i, "comet", Color("#3d6fb6"), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(_lane_x(i), ORIGIN.y + 1.0, ORIGIN.z + PARKED_Z)), 1.0)
		parked.append(pc)
	for i in cars.size():
		_teleport(i, KERB_Z + 13.0, true, 13.0)
	_input_all({})
	await _wait(1.0)
	_reset_probe()
	_input_all({"t": 1.0})
	await _wait(3.5)
	for i in cars.size():
		var pc: Vehicle = parked[i]
		_log("carcrash", i, "parked_up=%.2f parked_vy=%.1f" % [pc.global_transform.basis.y.dot(Vector3.UP), pc.linear_velocity.y])
	for pc in parked:
		(pc as Node).queue_free()
	# 7. wall crash at speed
	for i in cars.size():
		_teleport(i, KERB_Z + 14.0, true, 16.0)
	_reset_probe()
	_input_all({"t": 1.0})
	await _wait(4.5)
	for i in cars.size():
		_log("wall", i, "z=%.1f" % (cars[i].global_position.z - ORIGIN.z))
	# 8. upside down -> flip back
	for i in cars.size():
		var c: Vehicle = cars[i]
		c.global_transform = Transform3D(Basis(Vector3.FORWARD, PI), Vector3(_lane_x(i), ORIGIN.y + 2.5, ORIGIN.z - 40.0))
		c.linear_velocity = Vector3.ZERO
		c.angular_velocity = Vector3.ZERO
	_input_all({})
	await _wait(3.0)
	var could := []
	for c in cars:
		could.append((c as Vehicle).upside_t > 1.5)
		if (c as Vehicle).upside_t > 1.5:
			(c as Vehicle)._flip_back()
	_reset_probe()
	await _wait(2.5)
	for i in cars.size():
		_log("flip", i, "prompted=%s" % could[i])
	_sampling = false
	_input_all({})


## Photograph every body with full kits and a full load of crates (front 3/4 + rear 3/4).
func run_lineup(save: Callable) -> void:
	var full := {"engine": 2, "tires": 2, "suspension": 2, "cargo": 2, "festive": 2}
	for i in cars.size():
		var c: Vehicle = cars[i]
		c.apply_upgrades(full)
		var cap := int(Defs.CARGO_CAP.get(c.vtype, 0))
		cap = cap + int(Defs.UPGRADE_CARGO[2]) if cap > 0 else 0
		var trees := mini(2, cap) if i % 2 == 1 else 0
		var crates: Array = []
		for k in cap - trees:
			crates.append(["goods:carrot:5", "goods:cabbage:5", "goods:potato:5"][k % 3])
		c.set_cargo_visual(trees, crates)
	await _wait(2.0)
	cam.current = true
	for i in cars.size():
		var c: Vehicle = cars[i]
		var b := c.global_transform.basis
		var reach: float = 4.0 + c.chase_extra() * 0.8
		cam.global_position = c.global_position - b.z * reach + b.x * reach * 0.75 + Vector3(0, 2.0, 0)
		cam.look_at(c.global_position + Vector3(0, 0.8, 0), Vector3.UP)
		await _wait(0.35)
		save.call("front_%s" % c.vtype)
		cam.global_position = c.global_position + b.z * reach - b.x * reach * 0.6 + Vector3(0, 3.6, 0)
		cam.look_at(c.global_position + Vector3(0, 0.9, 0), Vector3.UP)
		await _wait(0.35)
		save.call("rear_%s" % c.vtype)
		print("[vlab] cargo %s cap=%d shown=%d" % [c.vtype, Defs.CARGO_CAP.get(c.vtype, 0), c.cargo_root.get_child_count()])


# ------------------------------------------------------------------ filmstrip
var _film_car: Vehicle
var _film_rigs: Array = []  # [holder, rig] per seat
var _film_view := Vector3(3.0, 2.2, 6.0)  # camera offset in the car's flat (yaw only) frame


func _process(delta: float) -> void:
	if _film_car == null:
		return
	var c := _film_car
	for i in _film_rigs.size():
		var h: Node3D = _film_rigs[i][0]
		var r: CharacterRig = _film_rigs[i][1]
		h.global_transform = c.seat_transform(i)
		r.steer = c.steer / maxf(float(c.def.get("steer", 0.55)), 0.1)
		r.animate(delta, Vector3.ZERO, true, "drive" if i == 0 else "sit")
	var yaw := Basis(Vector3.UP, c.global_rotation.y)
	cam.global_position = c.global_position + yaw * _film_view
	cam.look_at(c.global_position + Vector3(0, 0.8, 0), Vector3.UP)


func _film_shot(save: Callable, label: String, view: Vector3) -> void:
	var c := _film_car
	_film_view = view
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	save.call("%s_%s" % [c.vtype, label])
	var lv := c.global_transform.basis.inverse() * c.linear_velocity
	var wy := ""
	for w in c.wheels:
		wy += " %.2f" % (float((w.node as Node3D).position.y) - float(w.rest_y))
	print("[film] %-10s %-9s fwd=%5.1f lat=%4.1f steer=%5.2f lean_deg=(%.1f, %.1f) squash=%.2f wheel_dy=[%s ] lamps=%d hold=%s drift=%.2f up=%.2f" % [c.vtype, label, -lv.z, lv.x, c.steer, rad_to_deg(c.model.rotation.x), rad_to_deg(c.model.rotation.z), c.model.scale.y / maxf(c.model.scale.x, 0.001), wy, c.lamp_bits, c._hold, c.drift_amount, c.global_transform.basis.y.dot(Vector3.UP)])


## Filmstrip (`--shot vfilm` or `--shot vfilm_<type>`): each car in turn drives a short scripted loop
## with people in the seats while a camera rides along. Nine stills per car (rest, launch, speed,
## steer left, steer right, brake, reverse, night lights, night brake) plus one [film] line each.
func run_film(save: Callable, only: String = "") -> void:
	process_priority = 50
	cam.current = true
	cam.fov = 52.0
	cam.near = 0.1
	var who := 0
	for i in cars.size():
		var c: Vehicle = cars[i]
		if only != "" and c.vtype != only:
			continue
		Game.minutes = 12.0 * 60.0
		_teleport(i, -20.0, false, 0.0)
		for k in int(c.def.get("seats", 2)):
			var a := Settings.random_appearance()
			a.char = HumanBody.PEOPLE[who % HumanBody.PEOPLE.size()]
			who += 1
			var h := Node3D.new()
			add_child(h)
			var r := CharacterRig.new()
			r.rotation.y = PI
			h.add_child(r)
			r.build(a)
			r.seat_type = c.vtype
			_film_rigs.append([h, r])
		_film_car = c
		var e := c.chase_extra()
		var rear := Vector3(2.7 + e * 0.4, 2.3, 5.6 + e)
		var front := Vector3(-2.3 - e * 0.3, 1.7, -5.4 - e)
		var side := Vector3(-5.6 - e, 1.3, -0.2)
		c.test_input = {"t": 0.0}
		await _wait(1.6)
		await _film_shot(save, "a_rest", side)
		c.test_input = {"t": 1.0}
		await _wait(0.45)
		await _film_shot(save, "b_launch", side)
		await _wait(2.6)
		await _film_shot(save, "c_speed", rear)
		c.test_input = {"t": 0.7, "s": 1.0}
		await _wait(0.7)
		await _film_shot(save, "d_left", front)
		c.test_input = {"t": 0.7, "s": -1.0}
		await _wait(1.2)
		await _film_shot(save, "e_right", front)
		c.test_input = {"b": 1.0}
		await _wait(0.3)
		await _film_shot(save, "f_brake", rear)
		await _wait(3.0)
		await _film_shot(save, "g_reverse", rear)
		c.test_input = {"t": 0.0}
		Game.minutes = 23.0 * 60.0
		await _wait(1.6)
		c.test_input = {"t": 0.6}
		await _wait(1.5)
		await _film_shot(save, "h_night", front)
		c.test_input = {"b": 1.0}
		await _wait(0.3)
		await _film_shot(save, "i_nbrake", rear)
		c.test_input = {}
		_film_car = null
		for pair in _film_rigs:
			(pair[0] as Node).queue_free()
		_film_rigs.clear()
		await _wait(0.2)
	Game.minutes = 12.0 * 60.0


# ------------------------------------------------------------------ real slope (Sled Hill)
## Hill test (`--shot vslope`): on the steepest part of Sled Hill a sled, the snowmobile, a car and
## the box truck each (1) stand with nobody on, (2) get a rider who touches nothing, (3) get a short
## push and coast. Prints one [slope] line per vehicle: how far it crept in (1)+(2), how fast it
## went after (3). Lab node is added to the world without build().
func run_slope(world_root: Node3D, save: Callable, only: String = "") -> void:
	process_priority = 50
	cam = Camera3D.new()
	cam.fov = 52.0
	cam.near = 0.1
	cam.far = 900.0
	world_root.add_child(cam)
	if main and main.has_method("_attach_fx"):
		main.call("_attach_fx", cam)
	cam.current = true
	# steepest spot on the hill
	var best := Vector2.ZERO
	var best_g := 0.0
	var best_dir := Vector2.RIGHT
	for ri in range(8, 46, 2):
		for ai in 24:
			var ang := TAU * float(ai) / 24.0
			var q := MapBuilder.SLED_HILL + Vector2(cos(ang), sin(ang)) * float(ri)
			if q.distance_to(Vector2(-222.0, 262.0)) < 30.0:
				continue  # the cabin stands there
			var gx := (MapBuilder.height(q.x + 1.0, q.y) - MapBuilder.height(q.x - 1.0, q.y)) * 0.5
			var gz := (MapBuilder.height(q.x, q.y + 1.0) - MapBuilder.height(q.x, q.y - 1.0)) * 0.5
			var gl := Vector2(gx, gz).length()
			if gl > best_g:
				best_g = gl
				best = q
				best_dir = -Vector2(gx, gz).normalized()  # downhill
	print("[slope] steepest spot (%.0f, %.0f) = %.1f deg" % [best.x, best.y, rad_to_deg(atan(best_g))])
	var side := Vector2(-best_dir.y, best_dir.x)
	var n := 0
	for type: String in ["sled", "frosty", "comet", "hauler"]:
		var at := best + side * (float(n) - 1.5) * 5.0
		n += 1
		if only != "" and type != only:
			continue
		var c := Vehicle.new()
		world_root.add_child(c)
		var yaw := atan2(-best_dir.x, -best_dir.y)  # nose (-Z) points downhill
		c.setup("SLOPE_%s" % type, type, Color("#c0392b"), Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, MapBuilder.height(at.x, at.y) + 0.9, at.y)), 1.0)
		await _wait(2.5)  # settle, nobody on it
		var p0 := c.global_position
		var a := Settings.random_appearance()
		a.char = HumanBody.PEOPLE[n % HumanBody.PEOPLE.size()]
		var h := Node3D.new()
		add_child(h)
		var r := CharacterRig.new()
		r.rotation.y = PI
		h.add_child(r)
		r.build(a)
		r.seat_type = type
		_film_rigs.append([h, r])
		_film_car = c
		_film_view = Vector3(4.2, 1.6, -3.4)
		c.test_input = {"t": 0.0}  # somebody sits down and touches nothing
		await _wait(4.0)
		var crept := c.global_position.distance_to(p0)
		await RenderingServer.frame_post_draw
		save.call("%s_a_sitting" % type)
		c.test_input = {"t": 1.0}  # push off
		await _wait(0.4)
		c.test_input = {"t": 0.0}
		await _wait(2.6)
		var v3 := c.linear_velocity.length()
		var went := c.global_position.distance_to(p0)
		await RenderingServer.frame_post_draw
		save.call("%s_b_going" % type)
		c.test_input = {"b": 1.0}  # brake until it stands, then let go of everything
		var t := 0.0
		while t < 6.0 and not c._hold:
			await get_tree().physics_frame
			t += 1.0 / 60.0
		await _wait(0.1)
		c.test_input = {"t": 0.0}
		var p1 := c.global_position
		await _wait(3.0)
		var rolled := c.global_position.distance_to(p1)
		var held := c._hold
		c.test_input = {"b": 1.0}  # brake key again from standing: backs up the hill
		await _wait(2.0)
		var back := (c.global_transform.basis.inverse() * c.linear_velocity).z
		c.test_input = {"hb": true}  # handbrake from a crawl, then hands off
		await _wait(1.5)
		c.test_input = {"t": 0.0}
		var p2 := c.global_position
		await _wait(3.0)
		print("[slope] %-8s crept_while_sitting=%.2f m  speed_3s_after_push=%.1f m/s  went=%.1f m  brake_stop_took=%.1f s  rolled_after_stop=%.2f m (hold=%s)  reverse_after_2s=%.1f m/s  crept_after_handbrake=%.2f m (hold=%s) up=%.2f" % [type, crept, v3, went, t, rolled, held, back, c.global_position.distance_to(p2), c._hold, c.global_transform.basis.y.dot(Vector3.UP)])
		c.test_input = {}
		_film_car = null
		for pair in _film_rigs:
			(pair[0] as Node).queue_free()
		_film_rigs.clear()
		await _wait(0.2)


# ------------------------------------------------------------------ getting in and out
## Door test (`--shot vexit` or `--shot vexit_<type>`): the real player walks up to parked vehicles
## in the real world, gets in with the game's own E-key path, sits two seconds touching nothing,
## and gets out the same way. Prints one [exit] line per vehicle: how fast and how far the vehicle
## moved while getting in, while sitting, and after getting out (all should be about zero), and
## where the player ended up. Lab node is added to the world without build().
func run_exit(world_root: Node3D, save: Callable, only: String = "") -> void:
	var p := get_tree().get_first_node_in_group("local_player") as Player
	var seen := {}
	var bad := 0
	var parked_root: Node = world_root.get("vehicles_root")
	for v: Vehicle in parked_root.get_children().filter(func(n: Node) -> bool: return n is Vehicle):
		if seen.has(v.vtype) or (only != "" and v.vtype != only):
			continue
		if Game.driver_of(String(v.name)) != 0:
			continue
		seen[v.vtype] = true
		for round_i in 2:
			var side := v.global_transform.basis.x.slide(Vector3.UP).normalized()
			p.global_position = v.global_position + side * (v.half_width() + 1.6) + Vector3(0, 0.4, 0)
			p.velocity = Vector3.ZERO
			await _wait(0.8)
			var p0 := v.global_position
			v.interact(p)
			var in_v := await _watch(v, 0.6)
			var sit_v := await _watch(v, 2.0)
			var seated := p.seat_vehicle == v
			var p1 := v.global_position
			if round_i == 0:
				await RenderingServer.frame_post_draw
				save.call("%s_a_in" % v.vtype)
			p._do_interact()
			var out_v := await _watch(v, 2.5)
			var moved_in := p1.distance_to(p0)
			var moved_out := v.global_position.distance_to(p1)
			var gap := p.global_position.distance_to(v.global_position)
			var ok := seated and p.seat_vehicle == null and in_v < 1.0 and sit_v < 1.0 and out_v < 1.0 and moved_in < 0.3 and moved_out < 0.3 and gap < 6.0 and p.state == "walk"
			if not ok:
				bad += 1
			print("[exit] %-10s try=%d got_in=%s  in: max %.2f m/s  sitting: max %.2f m/s moved %.2f m  out: max %.2f m/s moved %.2f m  player %.1f m from it, state=%s  %s" % [v.vtype, round_i + 1, seated, in_v, sit_v, moved_in, out_v, moved_out, gap, p.state, "ok" if ok else "BAD"])
			if round_i == 0:
				await RenderingServer.frame_post_draw
				save.call("%s_b_out" % v.vtype)
			if p.seat_vehicle != null:
				p._do_interact()
				await _wait(1.0)
	# both sides blocked (a tight garage): the way out is behind the vehicle, clear of its tail
	var done := {}
	for v: Vehicle in parked_root.get_children().filter(func(n: Node) -> bool: return n is Vehicle):
		if done.has(v.vtype) or (only != "" and v.vtype != only):
			continue
		done[v.vtype] = true
		var walls: Array[StaticBody3D] = []
		for sgn: float in [-1.0, 1.0]:
			var wall := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.4, 4.0, 5.0)
			cs.shape = box
			wall.add_child(cs)
			world_root.add_child(wall)
			wall.global_transform = Transform3D(v.global_transform.basis.orthonormalized(), v.global_position + v.global_transform.basis.x.normalized() * sgn * (v.half_width() + 1.8) + Vector3(0, 1.0, 0))
			walls.append(wall)
		await _wait(0.2)
		var spot: Vector3 = p._exit_spot(v)
		var behind := (spot - v.global_position).dot(v.global_transform.basis.z.slide(Vector3.UP).normalized())
		var clear := behind - v.half_length()
		var on_top := Vector2(spot.x - v.global_position.x, spot.z - v.global_position.z).length() < 0.5 and spot.y > v.global_position.y + 1.0  # behind is blocked too
		var fine := on_top or (clear > 0.7 and absf(spot.y - v.global_position.y) < 2.0)
		if not fine:
			bad += 1
		print("[exit] %-10s sides blocked: gets out %.1f m behind the middle = %.1f m clear of the tail  %s" % [v.vtype, behind, clear, ("ok (on the roof: behind is blocked too)" if on_top else "ok") if fine else "BAD"])
		for wall in walls:
			wall.queue_free()
		await _wait(0.1)
	print("[exit] vehicles=%d bad=%d" % [seen.size(), bad])


# ------------------------------------------------------------------ the real E key at the door
var _key_car: Vehicle = null


## Presses and lets go of the key that is bound to an action, through the game's normal key handling.
func _press(action: String) -> void:
	for ev in InputMap.action_get_events(action):
		var k := ev as InputEventKey
		if k == null:
			continue
		var down := k.duplicate() as InputEventKey
		down.pressed = true
		Input.parse_input_event(down)
		await get_tree().create_timer(0.08).timeout
		var up := k.duplicate() as InputEventKey
		up.pressed = false
		Input.parse_input_event(up)
		return


func _parked(world_root: Node3D, type: String) -> Vehicle:
	var parked_root: Node = world_root.get("vehicles_root")
	for n in parked_root.get_children():
		if n is Vehicle and (n as Vehicle).vtype == type:
			return n
	return null


func _key_cam(world_root: Node3D, v: Vehicle) -> void:
	if cam == null:
		cam = Camera3D.new()
		cam.fov = 48.0
		cam.far = 900.0
		world_root.add_child(cam)
		if main and main.has_method("_attach_fx"):
			main.call("_attach_fx", cam)
	var fwd := -v.global_transform.basis.z.slide(Vector3.UP).normalized()
	var side := v.global_transform.basis.x.slide(Vector3.UP).normalized()
	cam.global_position = v.global_position - fwd * 12.5 + side * 3.0 + Vector3(0, 4.6, 0)
	cam.look_at(v.global_position + Vector3(0, 0.8, 0), Vector3.UP)
	cam.current = true


## Stand at the door and press E until seated (or 3 s are over). `door` = +1 right side, -1 left.
func _key_get_in(p: Player, v: Vehicle, door: float) -> bool:
	var side := v.global_transform.basis.x.slide(Vector3.UP).normalized() * door
	p.global_position = v.global_position + side * (v.half_width() + 1.6) + Vector3(0, 0.4, 0)
	p.velocity = Vector3.ZERO
	await _wait(0.9)
	await _press("interact")
	var t := 0.0
	while t < 3.0 and p.seat_vehicle != v:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
	return p.seat_vehicle == v


## Watches a vehicle for `secs` seconds: [top speed, farthest from `from`, highest above `from`].
## Speed is taken from how far it moved per step, so it also works for a car another PC drives.
func _key_watch(v: Vehicle, from: Vector3, secs: float, save: Callable, tag: String) -> Array:
	var marks := [0.15, 0.5, 2.0]
	var mi := 0
	var top := 0.0
	var far := 0.0
	var high := 0.0
	var t := 0.0
	var last := v.global_position
	var step := 1.0 / float(Engine.physics_ticks_per_second)
	while t < secs:
		await get_tree().physics_frame
		t += step
		top = maxf(top, maxf(v.linear_velocity.length(), v.global_position.distance_to(last) / step))
		last = v.global_position
		far = maxf(far, v.global_position.distance_to(from))
		high = maxf(high, v.global_position.y - from.y)
		if mi < marks.size() and t >= float(marks[mi]):
			mi += 1
			if tag != "":
				await RenderingServer.frame_post_draw
				save.call("%s_%d" % [tag, mi])
	return [top, far, high]


## Door test with the real E key (`--shot vkey`): the host walks to a parked car, presses E, sits two
## seconds, presses E again. Then the same with the forced exit an arrest does. `--shot vkeyold`
## runs it with the old getting-out code (body solid during the jump to the door) for the "before"
## pictures. On two PCs: `--shot vkeypas` on the host (gets in as passenger and out again) and
## `--join ... --shot vkeydrv` on the friend who drives. One [key] line per case.
func run_key(world_root: Node3D, save: Callable, mode: String) -> void:
	var p := get_tree().get_first_node_in_group("local_player") as Player
	var bad := 0
	if mode == "old":
		Events.local_player_vehicle_changed.connect(func(now: Node) -> void:
			if now == null and _key_car and is_instance_valid(_key_car):
				p.remove_collision_exception_with(_key_car)
				(p.get_node("CollisionShape3D") as CollisionShape3D).disabled = false)
	if mode == "drv":
		# the friend: drives the sedan, waits for the host to get in and out again as passenger
		var v := _parked(world_root, "comet")
		_key_car = v
		var seated := await _key_get_in(p, v, 1.0)
		_key_cam(world_root, v)
		print("[key] friend at the wheel: seated=%s (seat %d)" % [seated, p.seat_index])
		var t := 0.0
		while t < 60.0 and not _has_passenger(v):
			await get_tree().process_frame
			t += get_process_delta_time()
		var got := _has_passenger(v)
		await _wait(1.5)
		var from := v.global_position
		await RenderingServer.frame_post_draw
		save.call("pas_0")
		t = 0.0
		while t < 30.0 and _has_passenger(v):
			await get_tree().physics_frame
			t += 1.0 / float(Engine.physics_ticks_per_second)
		var r := await _key_watch(v, from, 3.0, save, "pas")
		var ok := seated and got and float(r[0]) < 1.0 and float(r[1]) < 0.3
		print("[key] passenger got out (seen on the driver's PC): passenger_sat=%s  car top speed %.2f m/s, moved %.2f m, rose %.2f m  %s" % [got, r[0], r[1], r[2], "ok" if ok else "BAD"])
		await _wait(1.0)
		return
	if mode == "pas":
		# the host: waits for the friend to sit at the wheel, gets in on the other side, gets out
		var v := _parked(world_root, "comet")
		_key_car = v
		var t := 0.0
		while t < 90.0 and Game.driver_of(String(v.name)) == 0:
			await get_tree().process_frame
			t += get_process_delta_time()
		await _wait(2.0)
		var seated := await _key_get_in(p, v, -1.0)
		print("[key] host as passenger: seated=%s (seat %d), driver is player %d" % [seated, p.seat_index, Game.driver_of(String(v.name))])
		_key_cam(world_root, v)
		await _wait(2.5)
		var from := v.global_position
		await _press("interact")
		var r := await _key_watch(v, from, 3.0, save, "hostview")
		var gap := p.global_position.distance_to(v.global_position)
		var ok := seated and p.seat_vehicle == null and float(r[1]) < 0.3 and gap < 6.0 and p.state == "walk"
		if not ok:
			bad += 1
		print("[key] host passenger pressed E (seen on the host): out=%s  car top speed %.2f m/s, moved %.2f m  host stands %.1f m from it, state=%s  %s" % [p.seat_vehicle == null, r[0], r[1], gap, p.state, "ok" if ok else "BAD"])
		await _wait(7.0)
		return
	for case: Array in [["comet", "driver"], ["puddle", "driver"], ["bramble", "arrest"]]:
		var v := _parked(world_root, String(case[0]))
		if v == null:
			continue
		_key_car = v
		var tag := "%s_%s" % [case[1], case[0]]
		var p0 := v.global_position
		var seated := await _key_get_in(p, v, 1.0)
		_key_cam(world_root, v)
		var sit := await _key_watch(v, p0, 2.0, save, "")
		var from := v.global_position
		await RenderingServer.frame_post_draw
		save.call(tag + "_0")
		if String(case[1]) == "arrest":
			# what the Sheriff's arrest does: pulls you out of the seat, then knocks you over
			Game.request("exit_vehicle", [String(v.name)])
			_arrest_fall(p)
		else:
			await _press("interact")
		var r := await _key_watch(v, from, 3.0, save, tag)
		var gap := p.global_position.distance_to(v.global_position)
		var ok := seated and p.seat_vehicle == null and float(sit[0]) < 1.0 and float(r[0]) < 1.0 and float(r[1]) < 0.3 and gap < (16.0 if String(case[1]) == "arrest" else 8.0)
		if not ok:
			bad += 1
		print("[key] %-7s %-8s got_in_with_E=%s  sitting: top %.2f m/s  after getting out: car top speed %.2f m/s, moved %.2f m, rose %.2f m  player %.1f m from it, state=%s  %s" % [case[1], case[0], seated, sit[0], r[0], r[1], r[2], gap, p.state, "ok" if ok else "BAD"])
		var wt := 0.0
		while wt < 8.0 and p.state != "walk":
			await get_tree().process_frame
			wt += get_process_delta_time()
		await _wait(0.5)
	print("[key] mode=%s bad=%d" % [mode if mode != "" else "new", bad])


func _has_passenger(v: Vehicle) -> bool:
	var arr: Array = Game.seats.get(String(v.name), [])
	for i in range(1, arr.size()):
		if int(arr[i]) != 0:
			return true
	return false


func _arrest_fall(p: Player) -> void:
	await get_tree().create_timer(0.5).timeout
	if is_instance_valid(p) and p.state == "walk" and not p.seat_vehicle:
		var back: Vector3 = p.global_transform.basis.z
		p.start_ragdoll_local(back * 4.0 + Vector3(0, 3.0, 0), back * 60.0)


# ------------------------------------------------------------------ tyres on the ground
var _tm_cache := {}


## Ground-contact check (`--shot vtyre` or `--shot vtyre_<type>`): every vehicle type is put on every
## kind of ground (roads, drive, yard, car lot, snow, a hill). Per wheel it prints how far the
## tyre's lowest point is BELOW (+) or ABOVE (-) the ground you see ("seen") and the ground the
## physics feels ("felt"), in cm. Side-on pictures at wheel level are saved for the main road, for
## the sedan everywhere and for every bad case.
func run_tyres(world_root: Node3D, save: Callable, only: String = "") -> void:
	if only.begins_with("pp"):   # checks of the physics speed job (tools/phys_check.gd)
		await PhysCheck.run(self, world_root, save, only.substr(2))
		return
	process_priority = 50
	cam = Camera3D.new()
	cam.fov = 30.0
	cam.near = 0.1
	cam.far = 900.0
	world_root.add_child(cam)
	if main and main.has_method("_attach_fx"):
		main.call("_attach_fx", cam)
	cam.current = true
	# town traffic off: a test vehicle dropped into a lane lands on (or queues behind) a passing car
	for tn in get_tree().get_nodes_in_group("traffic"):
		tn.process_mode = Node.PROCESS_MODE_DISABLED
		if tn is Node3D:
			(tn as Node3D).visible = false
		if tn is CollisionObject3D:
			(tn as CollisionObject3D).collision_layer = 0
	await _wait(0.3)
	var spots: Array = []  # [name, where (x, z), yaw]
	spots.append(["main_road", Vector2(-60, 2.6), PI * 0.5])
	var lp := MapBuilder.loop_point(0.9)
	var lt := (MapBuilder.loop_point(0.92) - lp).normalized()
	spots.append(["ring_road", lp + Vector2(-lt.y, lt.x) * 2.4, atan2(-lt.x, -lt.y)])
	var seen_kind := {}
	for sr: Array in MapBuilder.SIDE_ROADS:
		var kind := String(sr[2])
		if seen_kind.has(kind):
			continue
		seen_kind[kind] = true
		var ra: Vector2 = sr[0][0]
		var rb: Vector2 = sr[0][1]
		var rd := (rb - ra).normalized()
		spots.append(["side_" + kind, ra.lerp(rb, 0.5), atan2(-rd.x, -rd.y)])
	spots.append(["ranch_drive", Vector2(-190, 0.6), PI * 0.5])
	spots.append(["ranch_yard", Vector2(-218.5, 3.0), PI * 0.5])
	var dl: Array = MapBuilder.SHOP_SPOTS.dealer
	spots.append(["dealer_lot", Vector2(float(dl[0]) + 5.0, float(dl[1]) + 37.0), 0.0])
	spots.append(["town_side", Vector2(176, 20), 0.0])
	spots.append(["snow_field", Vector2(-120, 60), 0.0])
	spots.append(["creek_bridge", Vector2(73, 162), 0.0])
	spots.append(["downtown_walk", Vector2(262, 310), PI * 0.5])
	var hq := MapBuilder.SLED_HILL + Vector2(36, 0)
	var hgx := (MapBuilder.height(hq.x + 1.0, hq.y) - MapBuilder.height(hq.x - 1.0, hq.y)) * 0.5
	var hgz := (MapBuilder.height(hq.x, hq.y + 1.0) - MapBuilder.height(hq.x, hq.y - 1.0)) * 0.5
	spots.append(["hill_%d_deg" % int(rad_to_deg(atan(Vector2(hgx, hgz).length()))), hq, atan2(hgx, hgz)])
	# `vtyre_comet+bramble+...`: only these types, only the grounds the drive check needs
	var pick: Array = []
	if only.contains("+"):
		pick = Array(only.split("+"))
		only = ""
		spots = spots.filter(func(sp: Array) -> bool: return String(sp[0]) in ["main_road", "ranch_yard", "dealer_lot", "ranch_drive", "creek_bridge", "side_dirt"])
	var n := 0
	var bad := 0
	for spot: Array in spots:
		var at: Vector2 = spot[1]
		var at3 := Vector3(at.x, MapBuilder.height(at.x, at.y), at.y)
		var ground := _ground_meshes(world_root, at3)
		var worst_low := 0.0
		var worst_high := 0.0
		for type: String in TYPES:
			if only == "parked" or (only != "" and type != only) or (not pick.is_empty() and not (type in pick)):
				continue
			var c := Vehicle.new()
			world_root.add_child(c)
			c.setup("TYRE_%d" % n, type, Color("#c0392b"), Transform3D(Basis(Vector3.UP, float(spot[2])), at3 + Vector3(0, 0.7, 0)), 1.0)
			n += 1
			await _wait(2.4)
			var seen := ""
			var felt := ""
			var size_err := 0.0
			var is_bad := false
			var hidden: bool = c.def.get("hidden_wheels", false)
			for w: Dictionary in c.wheels:
				var pr := _tyre_probe(c, w, ground)
				seen += " %+5.1f" % (float(pr[0]) * 100.0)
				felt += " %+5.1f" % (float(pr[1]) * 100.0)
				size_err = maxf(size_err, absf(float(pr[2])))
				if not hidden:
					worst_low = maxf(worst_low, float(pr[0]))
					worst_high = minf(worst_high, float(pr[0]))
					if absf(float(pr[0])) > 0.02:
						is_bad = true
			var low := _lowest_point(c, ground)
			if hidden and absf(low) > 0.02:
				is_bad = true
			if is_bad:
				bad += 1
			print("[tyre] %-12s %-10s seen:%s | felt:%s | wheel size off by %.1f cm | lowest point of the vehicle %+.1f cm from the ground you see | tilt %.1f deg  %s" % [spot[0], type, seen, felt, size_err * 100.0, low * 100.0, rad_to_deg(acos(clampf(c.global_transform.basis.y.dot(Vector3.UP), -1.0, 1.0))), "BAD" if is_bad else "ok"])
			if is_bad or type == "comet" or String(spot[0]) == "main_road" or not pick.is_empty():
				var right := c.global_transform.basis.x.normalized()
				var mid := c.global_position + Vector3(0, 0.32, 0)
				cam.global_position = mid + right * 7.5
				cam.look_at(mid, Vector3.UP)
				await get_tree().process_frame
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
				save.call("%s_%s" % [spot[0], type])
			if String(spot[0]) == "main_road":
				c.test_input = {"t": 0.6}
				var lo := 9.0
				var hi := -9.0
				var tt := 0.0
				var from0 := c.global_position
				while tt < 3.0:
					await get_tree().physics_frame
					tt += 1.0 / float(Engine.physics_ticks_per_second)
					if tt > 0.9 and not hidden:
						for w: Dictionary in c.wheels:
							var pr2 := _tyre_probe(c, w, ground)
							lo = minf(lo, float(pr2[0]))
							hi = maxf(hi, float(pr2[0]))
				print("[tyre] %-12s %-10s driving, %.0f km/h after %.0f m: tyres between %.1f cm above and %.1f cm below the road you see" % [spot[0], type, c.linear_velocity.length() * 3.6, c.global_position.distance_to(from0), -lo * 100.0, hi * 100.0])
				c.test_input = {}
			c.queue_free()
			await _wait(0.15)
		print("[tyre] == %-12s worst: %.1f cm under, %.1f cm hovering" % [spot[0], worst_low * 100.0, -worst_high * 100.0])
	# the vehicles the game itself parks at the start, as they stand
	var parked_root: Node = world_root.get("vehicles_root")
	if parked_root and pick.is_empty():
		for v: Vehicle in parked_root.get_children().filter(func(nd: Node) -> bool: return nd is Vehicle):
			var g2 := _ground_meshes(world_root, v.global_position)
			var seen2 := ""
			for w: Dictionary in v.wheels:
				seen2 += " %+5.1f" % (float(_tyre_probe(v, w, g2)[0]) * 100.0)
			var felt2 := ""
			var worst2 := 0.0
			for w: Dictionary in v.wheels:
				var pr3 := _tyre_probe(v, w, g2)
				felt2 += " %+5.1f" % (float(pr3[1]) * 100.0)
				worst2 = maxf(worst2, absf(float(pr3[0])))
			var low2 := _lowest_point(v, g2)
			var hidden2: bool = v.def.get("hidden_wheels", false)
			var bad2 := absf(low2) > 0.02 if hidden2 else worst2 > 0.02
			print("[tyre] parked %-10s at (%.1f, %.2f, %.1f) seen:%s | felt:%s | lowest point %+.1f cm | tilt %.1f deg | sleeping=%s on_ground=%s spring=%s  %s" % [v.vtype, v.global_position.x, v.global_position.y, v.global_position.z, seen2, felt2, low2 * 100.0, rad_to_deg(acos(clampf(v.global_transform.basis.y.dot(Vector3.UP), -1.0, 1.0))), v.sleeping, v.wheels.map(func(w: Dictionary) -> bool: return w.get("grounded", false)), v.wheels.map(func(w: Dictionary) -> float: return snappedf(float(w.get("comp", 0.0)), 0.01)), "BAD" if bad2 else "ok"])
			if bad2:
				_touching(v)
			if bad2 or v.vtype == "zephyr":
				var right2 := v.global_transform.basis.x.normalized()
				var mid2 := v.global_position + Vector3(0, 0.32, 0)
				cam.global_position = mid2 + right2 * 7.5
				cam.look_at(mid2, Vector3.UP)
				await get_tree().process_frame
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
				save.call("parked_%s_%d" % [v.vtype, int(absf(v.global_position.x) + absf(v.global_position.z))])
	print("[tyre] placements=%d bad=%d" % [n, bad])


## Every drawn surface around a spot that could be "the ground" there: [mesh node, its triangles, world -> mesh].
func _ground_meshes(world_root: Node3D, at: Vector3) -> Array:
	var out: Array = []
	for mi: MeshInstance3D in Toon._all_meshes(world_root):
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var box: AABB = mi.global_transform * mi.mesh.get_aabb()
		if at.x < box.position.x - 30.0 or at.x > box.end.x + 30.0 or at.z < box.position.z - 30.0 or at.z > box.end.z + 30.0:
			continue
		if box.end.y < at.y - 3.0 or box.position.y > at.y + 3.0 or maxf(box.size.x, box.size.z) < 1.0:
			continue
		var p: Node = mi
		var skip := false
		while p and p != world_root:
			if p is Vehicle or p is CharacterBody3D or p is AnimatableBody3D or p == self or p is Camera3D:
				skip = true
				break
			p = p.get_parent()
		if skip:
			continue
		if not _tm_cache.has(mi.mesh):
			_tm_cache[mi.mesh] = mi.mesh.generate_triangle_mesh()
		var tm: TriangleMesh = _tm_cache[mi.mesh]
		if tm == null or not tm.has_method("intersect_ray"):
			continue
		out.append([mi, tm, mi.global_transform.affine_inverse()])
	return out


## Height of the highest drawn surface below `from` along `down` (distance in m), or INF.
func _seen_ground(ground: Array, from: Vector3, down: Vector3) -> float:
	var best := INF
	for g: Array in ground:
		var inv: Transform3D = g[2]
		var hit: Dictionary = (g[1] as TriangleMesh).call("intersect_ray", inv * from, (inv.basis * down).normalized())
		if hit.is_empty():
			continue
		var d := ((g[0] as MeshInstance3D).global_transform * (hit.position as Vector3) - from).dot(down)
		if d > 0.0 and d < best:
			best = d
	return best


## One wheel: [tyre below the ground you see (m, minus = hovering), below the ground the physics
## feels, wheel radius the driving code uses minus the real one].
func _tyre_probe(c: Vehicle, w: Dictionary, ground: Array) -> Array:
	var pivot: Node3D = w.node
	var up := c.global_transform.basis.y.normalized()
	var centre := pivot.global_position
	var real_r := float(w.radius)
	var wm := pivot.get_child(0) as MeshInstance3D if pivot.get_child_count() > 0 else null
	if wm and wm.mesh and wm.visible:
		var box: AABB = wm.transform * wm.mesh.get_aabb()
		real_r = maxf(box.size.y, box.size.z) * 0.5 * pivot.global_transform.basis.get_scale().y
	var from := centre + up * 0.6
	var seen_d := _seen_ground(ground, from, -up)
	var q := PhysicsRayQueryParameters3D.create(from, from - up * 3.0, 1 | 4)
	q.exclude = [c.get_rid()]
	var hit := c.get_world_3d().direct_space_state.intersect_ray(q)
	var felt_d := INF if hit.is_empty() else from.distance_to(hit.position)
	return [real_r + 0.6 - seen_d, real_r + 0.6 - felt_d, float(w.radius) - real_r]


## Prints every solid thing a vehicle's body overlaps and what lies above and below its middle.
func _touching(v: Vehicle) -> void:
	var space := v.get_world_3d().direct_space_state
	for ch in v.get_children():
		var cs := ch as CollisionShape3D
		if cs == null or cs.shape == null:
			continue
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cs.shape
		q.transform = cs.global_transform
		q.collision_mask = 0xFFFFFFFF
		q.exclude = [v.get_rid()]
		for hit: Dictionary in space.intersect_shape(q, 16):
			var col := hit.collider as Node
			print("[tyre]    touches %s (%s) layer %d" % [col.get_path() if col else NodePath(""), col.get_class() if col else "?", (col as CollisionObject3D).collision_layer if col is CollisionObject3D else -1])
			if col and not String(col.name).begins_with("Ground"):
				for cc in col.get_children():
					var ccs := cc as CollisionShape3D
					if ccs and ccs.shape is BoxShape3D:
						print("[tyre]       its box: middle %s, size %s, turned %.0f deg" % [ccs.global_position, (ccs.shape as BoxShape3D).size, rad_to_deg(ccs.global_rotation.y)])
		var bs := cs.shape as BoxShape3D
		if bs:
			print("[tyre]    body box: size %s, bottom at y %.2f, top at y %.2f" % [bs.size, cs.global_position.y - bs.size.y * 0.5, cs.global_position.y + bs.size.y * 0.5])
	var from := v.global_position + Vector3(0, 6.0, 0)
	var ex: Array[RID] = [v.get_rid()]
	for _i in 6:
		var rq := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -9.0, 0), 0xFFFFFFFF)
		rq.exclude = ex
		var rh := space.intersect_ray(rq)
		if rh.is_empty():
			break
		var rc := rh.collider as Node
		print("[tyre]    straight down through the middle: %s at y %.2f" % [rc.get_path() if rc else NodePath(""), (rh.position as Vector3).y])
		ex.append(rh.rid)
	print("[tyre]    speed %.2f m/s, frozen=%s, weight %.0f kg, gravity x%.1f, owner peer %d" % [v.linear_velocity.length(), v.freeze, v.mass, v.gravity_scale, v.get_multiplayer_authority()])


## Lowest drawn point of a vehicle relative to the ground you see under its middle (m; minus = in the ground).
func _lowest_point(c: Vehicle, ground: Array) -> float:
	var low := INF
	var pivots: Array = c.wheels.map(func(w: Dictionary) -> Node: return w.node)
	for mi: MeshInstance3D in Toon._all_meshes(c.model):
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var on_wheel := false
		for pv: Node in pivots:
			if pv == mi or pv.is_ancestor_of(mi):
				on_wheel = true
		if on_wheel:
			continue
		var a := mi.mesh.get_aabb()
		for k in 8:
			var pt := mi.global_transform * a.get_endpoint(k)
			var d := _seen_ground(ground, pt + Vector3(0, 1.5, 0), Vector3.DOWN)
			if d < INF:
				low = minf(low, d - 1.5)
	return low if low < INF else 0.0


## Highest speed of a vehicle over the next `secs` seconds (sampled every physics step).
func _watch(v: Vehicle, secs: float) -> float:
	var top := 0.0
	var t := 0.0
	while t < secs:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		if is_instance_valid(v):
			top = maxf(top, v.linear_velocity.length())
	return top


## Prints the top-surface height profile of every body (rasterised triangles, vehicle space):
## used to place cargo beds. One line per car per lateral offset.
func measure() -> void:
	var tree := Props.carry_item("xmas_tree")
	add_child(tree)
	var bb := AABB()
	var first := true
	for mi in Toon._all_meshes(tree):
		var a: AABB = (tree.global_transform.affine_inverse() * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).mesh.get_aabb()
		bb = a if first else bb.merge(a)
		first = false
	print("[measure] tree aabb ", bb)
	tree.queue_free()
	for c in cars:
		var car: Vehicle = c
		var tris: Array = []
		var inv := car.global_transform.affine_inverse()
		for mi in Toon._all_meshes(car.model):
			var m := mi as MeshInstance3D
			if m.mesh == null or not m.is_visible_in_tree() or String(m.name).begins_with("wheel") or m.get_parent().name.begins_with("WheelPivot"):
				continue
			if m.get_parent() and String(m.get_parent().name) == "Kits" or _under_kits(m):
				continue
			var xf := inv * m.global_transform
			for s in m.mesh.get_surface_count():
				var arr := m.mesh.surface_get_arrays(s)
				var vv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var ii: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				var n := ii.size() if ii.size() > 0 else vv.size()
				for t in range(0, n, 3):
					var a := xf * vv[ii[t] if ii.size() > 0 else t]
					var b := xf * vv[ii[t + 1] if ii.size() > 0 else t + 1]
					var cc := xf * vv[ii[t + 2] if ii.size() > 0 else t + 2]
					tris.append([a, b, cc])
		for xo in [0.0, 0.35]:
			var line := "[measure] %-10s x=%.2f half_w=%.2f len=%.2f wheel_r=%.2f:" % [car.vtype, xo, car._half_w, car._length, car.wheel_radius]
			var z := -car._length * 0.5 - 0.2
			while z <= car._length * 0.5 + 0.2:
				var top := -9.0
				for tr in tris:
					var y := _tri_y(tr[0], tr[1], tr[2], xo, z)
					if y > top:
						top = y
				line += " %.1f:%s" % [z, ("%.2f" % top) if top > -9.0 else "-"]
				z += 0.2
			print(line)


func _under_kits(n: Node) -> bool:
	var p := n.get_parent()
	while p:
		if String(p.name) == "Kits":
			return true
		p = p.get_parent()
	return false


static func _tri_y(a: Vector3, b: Vector3, c: Vector3, x: float, z: float) -> float:
	var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
	if absf(d) < 1e-6:
		return -10.0
	var l1 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d
	var l2 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d
	var l3 := 1.0 - l1 - l2
	if l1 < -0.001 or l2 < -0.001 or l3 < -0.001:
		return -10.0
	return l1 * a.y + l2 * b.y + l3 * c.y
