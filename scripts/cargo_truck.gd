class_name CargoTruck
extends AnimatableBody3D
## A freight truck carrying the stores' stock round town (Defs.CARGO_TRUCKS). The host drives it
## along a traffic route (TrafficCar.routes); clients follow the host's distance-along-route
## updates, so everyone sees it in the same place.
## It stops behind anything in its lane (players, cars) and pulls over for a while on delivery
## stops near its stores: those are the moments to rob it from the back (see Heist).

const SPEED := 9.0
const STOP_TIME := 18.0
const STOP_DIST := 8.0
const MODEL := "truck-flat"
const MODEL_PATH := "res://assets/models/trucks/pinecrest_truck.glb"
const DOOR_SWING := 1.85      # radians the barn doors swing open (about 106 degrees)
const MAX_CRATES := 6

var index := 0
var shops: Array = []
var route := 0
var s := 0.0               # metres along the route
var speed_now := 0.0
var flags := 0             # 1 = delivery stop, 2 = blocked
var vel := Vector3.ZERO
var rear_local := Vector3(0, 1.0, 3.5)
var _stops: PackedFloat32Array = PackedFloat32Array()
var _stop_t := 0.0
var _stop_cool := 0.0
var _blocker := ""
var _blocked_t := 0.0
var _hold_t := 0.0
var _ignore_traffic_t := 0.0
var _ignore_vehicles_t := 0.0
var _tick := 0
var _net_s := 0.0
var _net_v := 0.0
var _net_age := 0.0
var _have_net := false
var _model: Node3D
var _crates: Node3D
var _hazards: Array[MeshInstance3D] = []
var _horn: AudioStreamPlayer3D
var _honked := false
var _fwd := Vector3.FORWARD
var _len := 6.0
var _bed_y := 1.0
var _bed_z := Vector2(0.0, 2.5)   # bed spans these local z values (rear part)
var _last := Vector3.INF
var _blink := 0.0
var _door: Node3D          # roll-up back door (rolls up while the truck is stopped)
var _door_open := 0.0
var _box_h := 2.4
var front := 3.0          # metres from the origin to the front bumper
var _wheels: Array[Node3D] = []
var _wheel_front: Array[bool] = []
var _doors: Array = [null, null]
var _lamp_head: MeshInstance3D
var _lamp_tail: MeshInstance3D
var _lamp_amber: MeshInstance3D
var _lamp_mats: Dictionary = {}
var _lamp_state := -1
var _beam: SpotLight3D
var _marker: MeshInstance3D
var _steer := 0.0
var _prev_fwd := Vector3.FORWARD
var _robbers_near := false
var _tick_vis := 0
var _last_speed := 0.0
var _spin := 0.0


func setup(r: int, frac: float) -> void:
	route = r
	var rt: Dictionary = TrafficCar.routes[r]
	s = float(rt.total) * frac
	_net_s = s
	_find_stops()
	_build()
	_place(0.0)


## Delivery stops: the point of our route nearest each of our stores' doors.
func _find_stops() -> void:
	var rt: Dictionary = TrafficCar.routes[route]
	var pts: PackedVector2Array = rt.pts
	var cum: PackedFloat32Array = rt.cum
	for shop in shops:
		var sp: Array = MapBuilder.SHOP_SPOTS.get(shop, [])
		if sp.is_empty():
			continue
		var door := Vector2(float(sp[0]), float(sp[1]))
		if MapPlan.on() and MapPlan.door(String(shop)) != Vector3.ZERO:   # --- mape seat --- the shop's door on the new map
			door = Vector2(MapPlan.door(String(shop)).x, MapPlan.door(String(shop)).z)
		var best := -1
		var best_d := 30.0
		for i in pts.size():
			var d := pts[i].distance_to(door)
			if d < best_d:
				if MapPlan.on() and _near_junction(pts[i]):   # --- mape seat --- never stand in a junction to unload
					continue
				best_d = d
				best = i
		if best >= 0:
			_stops.append(cum[best])


## --- mape seat --- Is this point of the route within 16 m of a junction of the lane graph (new map)?
static func _near_junction(p: Vector2) -> bool:
	for n in TrafficGraph.nodes:
		var j: TrafficGraph.Junction = n
		if j.ins.size() >= 2 and j.pos.distance_squared_to(p) < 16.0 * 16.0:
			return true
	return false


## Distance from s to an absolute track position, wrapped onto (-total/2, total/2].
static func wrap_diff(a: float, b: float, total: float) -> float:
	return fposmod(b - a + total * 0.5, total) - total * 0.5


func _build() -> void:
	collision_layer = 4
	collision_mask = 0
	sync_to_physics = true
	add_to_group("npc_cars")
	add_to_group("cargo_trucks")
	if not _build_model():
		_build_legacy()
	Interactable.make(self, to_global(rear_local), 2.8, _prompt, _rob, "Rear")
	_build_marker()


## The Pinecrest Freight box truck (Blender-scripted, art_src/scripts/trucks/build_trucks.py):
## red cab-over cab, green box with the company livery, barn doors that swing open, lights.
func _build_model() -> bool:
	var m := Props.load_model(MODEL_PATH, 1.0, 0.0)
	if m == null:
		return false
	_model = m
	m.rotation.y = PI
	add_child(m)
	var bb := AABB()
	var first := true
	for mi in Toon._all_meshes(m):
		var mm := mi as MeshInstance3D
		if mm.mesh == null:
			continue
		var a := Vehicle._rel_xform(mm, self) * mm.mesh.get_aabb()
		bb = a if first else bb.merge(a)
		first = false
		var nm := String(mm.name)
		if nm.begins_with("wheel") or nm.begins_with("lamps"):
			mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Props.set_vis_range(m, 320.0)
	for c in m.get_children():
		var nm := String(c.name)
		if nm.begins_with("wheel"):
			_wheels.append(c)
			_wheel_front.append(nm.begins_with("wheel-front"))
			(c as GeometryInstance3D).visibility_range_end = 140.0
		elif nm == "door-left":
			_doors[0] = c
		elif nm == "door-right":
			_doors[1] = c
		elif nm == "lamps-head":
			_lamp_head = c as MeshInstance3D
		elif nm == "lamps-tail":
			_lamp_tail = c as MeshInstance3D
		elif nm == "lamps-amber":
			_lamp_amber = c as MeshInstance3D
	var bf := m.find_child("mark-bed-front", false, false) as Node3D
	var br := m.find_child("mark-bed-rear", false, false) as Node3D
	if bf and br:
		var pf := m.transform * bf.position
		var pr := m.transform * br.position
		_bed_y = pf.y
		_bed_z = Vector2(minf(pf.z, pr.z) + 0.2, maxf(pf.z, pr.z) - 0.25)
	else:
		_bed_y = 1.35
		_bed_z = Vector2(bb.end.z - 4.0, bb.end.z - 0.5)
	_box_h = 2.4
	_len = bb.size.z
	front = -bb.position.z
	rear_local = Vector3(0, 1.0, bb.end.z + 0.9)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.5, bb.end.y - 0.35, bb.size.z - 0.1)
	cs.shape = box
	cs.position = Vector3(0, 0.35 + box.size.y * 0.5, bb.get_center().z)
	add_child(cs)
	_crates = Node3D.new()
	_crates.name = "Crates"
	add_child(_crates)
	_lamp_mats = {
		"head_off": Toon.mat(Color("#f3ead0"), 0.0), "head_on": Toon.mat(Color("#fff3c4"), 0.0, 3.0),
		"tail_off": Toon.mat(Color("#b8312c"), 0.0, 0.4), "tail_on": Toon.mat(Color("#ff3b30"), 0.0, 2.2),
		"tail_brake": Toon.mat(Color("#ff2a1f"), 0.0, 4.5),
		"amber_off": Toon.mat(Color("#d98a2b"), 0.0), "amber_on": Toon.mat(Color("#ffa630"), 0.0, 4.0),
	}
	if DisplayServer.get_name() != "headless":
		_beam = SpotLight3D.new()
		_beam.light_color = Color("#fff1cf")
		_beam.spot_range = 22.0
		_beam.spot_angle = 38.0
		_beam.light_energy = 2.2
		_beam.shadow_enabled = false
		_beam.position = Vector3(0, 1.1, -front + 0.2)
		_beam.rotation.x = -0.12
		_beam.visible = false
		add_child(_beam)
	_set_lamps(0)
	return true


## A soft gold ring on the road behind a stopped truck: "the back doors are here".
func _build_marker() -> void:
	_marker = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.62
	tm.outer_radius = 0.78
	tm.rings = 24
	tm.ring_segments = 6
	_marker.mesh = tm
	_marker.scale = Vector3(1.0, 0.12, 1.0)
	_marker.material_override = Toon.mat(Color("#e8b84a"), 0.0, 1.6)
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.position = Vector3(rear_local.x, 0.08, rear_local.z)
	_marker.visible = false
	add_child(_marker)


## Lamp state bits: 1 = night (headlights + tail lights), 2 = braking, 4 = hazards flash on.
func _set_lamps(state: int) -> void:
	if state == _lamp_state or _lamp_mats.is_empty():
		return
	_lamp_state = state
	var night := state & 1 != 0
	if _lamp_head:
		_lamp_head.material_override = _lamp_mats.head_on if night else _lamp_mats.head_off
	if _lamp_tail:
		_lamp_tail.material_override = _lamp_mats.tail_brake if state & 2 != 0 else (_lamp_mats.tail_on if night else _lamp_mats.tail_off)
	if _lamp_amber:
		_lamp_amber.material_override = _lamp_mats.amber_on if state & 4 != 0 else _lamp_mats.amber_off
	if _beam:
		_beam.visible = night


## Older look (Kenney flat-bed + a box on it), only used if the truck model is missing.
func _build_legacy() -> void:
	var bb := AABB(Vector3(-1.1, 0.2, -3.0), Vector3(2.2, 2.4, 6.0))
	_model = Props.kenney("car-kit", MODEL, Vehicle.MODEL_SCALE * 1.3, 0.0, Color("#d8574a"))
	if _model:
		_model.rotation.y = PI
		add_child(_model)
		Props.set_vis_range(_model, 300.0)
		var first := true
		for mi in Toon._all_meshes(_model):
			var m := mi as MeshInstance3D
			if m.mesh == null:
				continue
			var a := Vehicle._rel_xform(m, self) * m.mesh.get_aabb()
			bb = a if first else bb.merge(a)
			first = false
	# a big freight box on the flat bed, overhanging the back: green with a cream stripe,
	# the (fictional) company name painted on both sides, a roll-up door at the back
	var bed_y := bb.position.y + bb.size.y * 0.52
	var box_front := bb.end.z - bb.size.z * 0.58
	var box_back := bb.end.z + 0.7
	var bw := bb.size.x * 1.08
	_box_h = 2.2
	var blen := box_back - box_front
	var bc := Vector3(0, bed_y + _box_h * 0.5, (box_front + box_back) * 0.5)
	# hollow box (open at the back) so you can see the load when the door rolls up
	var green := Color("#3e7a55")
	var wall := 0.07
	for sx in [-1.0, 1.0]:
		Props.box(Vector3(wall, _box_h, blen), green, bc + Vector3(sx * (bw - wall) * 0.5, 0, 0), self, 0.35)
	Props.box(Vector3(bw, wall, blen), green, bc + Vector3(0, (_box_h - wall) * 0.5, 0), self, 1.0)
	Props.box(Vector3(bw, wall, blen), Color("#5a4a3e"), bc + Vector3(0, -(_box_h - wall) * 0.5, 0), self, 0.0)
	Props.box(Vector3(bw, _box_h, wall), green, Vector3(0, bc.y, box_front + wall * 0.5), self, 0.35)
	Props.box(Vector3(bw - wall * 2.0, _box_h - wall * 2.0, 0.02), Color("#2a2320"), Vector3(0, bc.y, box_front + wall + 0.02), self, 0.0)
	for sx in [-1.0, 1.0]:   # cream stripe along each side (outside only: the box is hollow)
		Props.box(Vector3(0.03, 0.32, blen + 0.02), Color("#fff7e8"), bc + Vector3(sx * (bw * 0.5 + 0.005), -_box_h * 0.18, 0), self, 0.0)
	Props.box(Vector3(bw + 0.08, 0.12, blen + 0.08), Color("#2f5d41"), Vector3(0, bed_y + _box_h + 0.03, bc.z), self, 1.0)
	for sx in [-1.0, 1.0]:
		var lbl := Label3D.new()
		lbl.text = "PINECREST FREIGHT"
		lbl.font_size = 96
		lbl.pixel_size = 0.0075
		lbl.outline_size = 14
		lbl.modulate = Color("#fff7e8")
		lbl.outline_modulate = Color("#24402f")
		lbl.double_sided = false
		lbl.position = Vector3(sx * (bw * 0.5 + 0.03), bc.y + _box_h * 0.12, bc.z)
		lbl.rotation.y = sx * PI * 0.5
		lbl.visibility_range_end = 90.0
		var f: Font = load("res://assets/fonts/Fredoka-Bold-Static.ttf") if ResourceLoader.exists("res://assets/fonts/Fredoka-Bold-Static.ttf") else null
		if f:
			lbl.font = f
		add_child(lbl)
	# the back door: slats, rolls up into the roof while stopped
	_door = Node3D.new()
	_door.name = "BackDoor"
	_door.position = Vector3(0, bed_y + _box_h, box_back + 0.03)
	add_child(_door)
	var door := Props.box(Vector3(bw * 0.92, _box_h * 0.94, 0.06), Color("#e9dabf"), Vector3(0, -_box_h * 0.5, 0), _door, 0.2)
	door.name = "Panel"
	for k in 6:
		Props.box(Vector3(bw * 0.92, 0.05, 0.08), Color("#b9a988"), Vector3(0, -_box_h * (0.12 + 0.15 * k), 0.01), _door, 0.0)
	Props.box(Vector3(0.5, 0.08, 0.12), Color("#5a4a3e"), Vector3(0, -_box_h * 0.88, 0.04), _door, 0.0)
	_len = box_back - bb.position.z
	front = -bb.position.z
	_bed_y = bed_y
	_bed_z = Vector2(box_front + 0.3, box_back - 0.4)
	rear_local = Vector3(0, 1.0, box_back + 1.0)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(bw, bed_y + _box_h - bb.position.y - 0.3, box_back - bb.position.z)
	cs.shape = box
	cs.position = Vector3(0, bb.position.y + 0.3 + box.size.y * 0.5, (bb.position.z + box_back) * 0.5)
	add_child(cs)
	_crates = Node3D.new()
	_crates.name = "Crates"
	add_child(_crates)
	# orange hazard lights at the back corners (blink while stopped)
	for sx in [-1.0, 1.0]:
		var hl := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.13
		sm.height = 0.26
		sm.radial_segments = 8
		sm.rings = 4
		hl.mesh = sm
		hl.material_override = Toon.mat(Color("#ffa630"), 0.0, 3.0)
		hl.position = Vector3(sx * bw * 0.44, bed_y + 0.25, box_back + 0.06)
		hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hl.visible = false
		add_child(hl)
		_hazards.append(hl)


## Crates on the bed show roughly how much stock the truck still carries.
func set_load(frac: float) -> void:
	if _crates == null:
		return
	for c in _crates.get_children():
		c.queue_free()
	var n := 0 if frac <= 0.0 else clampi(int(ceil(frac * MAX_CRATES)), 1, MAX_CRATES)
	var items: Array = []
	for shop in shops:
		items.append_array(Defs.SHOPS.get(shop, {}).get("sells", []))
	var span := _bed_z.y - _bed_z.x
	for i in n:
		var cr := Props.goods_crate(String(items[(i * 7 + index) % items.size()]) if not items.is_empty() else "")
		_crates.add_child(cr)
		cr.scale = Vector3.ONE * 1.5
		var bx := Props.bounds(cr)
		var row := i / 2
		cr.position = Vector3((float(i % 2) - 0.5) * 0.8, _bed_y + 0.07 - bx.position.y * cr.scale.y, _bed_z.y - minf(span, 2.4) * (float(row) + 0.5) / 3.0)
		cr.rotation.y = float(i) * 0.3


func crates_left() -> int:
	var left := 0
	for shop in shops:
		for it in (Game.stock.get(shop, {}) as Dictionary):
			left += int(Game.stock[shop][it])
	return left


func rear_pos() -> Vector3:
	return to_global(rear_local)


func _prompt(p: Node) -> String:
	if String(p.carrying) != "":
		return ""
	if speed_now > 1.0:
		return "Pinecrest Freight truck: block the road with your car to stop it"
	if crates_left() == 0:
		return "Pinecrest Freight truck: empty (the trucks load up again at 4:00)"
	var h := fmod(Game.minutes / 60.0, 24.0)
	var odds := "good odds, it's dark" if (h >= 21.0 or h < 6.5) else "risky in daylight"
	return "E: Rob the Pinecrest Freight truck (%s)" % odds


func _rob(p: Node) -> void:
	if String(p.carrying) == "" and speed_now <= 1.0:
		Game.request("rob_truck", [index])


# ======================================================================== driving (host)
func host_step(delta: float) -> void:
	var total: float = TrafficCar.routes[route].total
	_stop_cool -= delta
	_ignore_traffic_t -= delta
	_ignore_vehicles_t -= delta
	var want := SPEED
	flags = 0
	if _stop_t > 0.0:
		_stop_t -= delta
		want = 0.0
		flags = 1
	else:
		_tick += 1
		if _tick % 6 == 0:
			_blocker = _blocked()
		if _blocker == "" and _hold_t > 0.0:
			_hold_t -= delta
			want = 0.0
			flags = 1
		elif _blocker != "":
			want = 0.0
			flags = 2
			_hold_t = 3.5
			_blocked_t += delta
			if _blocker == "traffic" and _blocked_t > 4.0:
				_ignore_traffic_t = 3.0
				_blocked_t = 0.0
				_blocker = ""
			elif _blocker == "vehicles" and _blocked_t > 60.0:
				_ignore_vehicles_t = 5.0   # an abandoned car: squeeze past eventually
				_blocked_t = 0.0
				_blocker = ""
		else:
			_blocked_t = 0.0
			if _stop_cool <= 0.0:
				for st in _stops:
					var ahead := fposmod(st - s, total)
					if ahead < 14.0:
						want = minf(want, ahead * 0.7 + 0.4)
					if ahead < 0.6:
						_stop_t = STOP_TIME
						_stop_cool = STOP_TIME + 20.0
	var rate := 14.0 if flags == 2 else (4.0 if want < speed_now else 2.5)
	speed_now = move_toward(speed_now, want, rate * delta)
	s = fposmod(s + speed_now * delta, total)
	_place(delta)


func _blocked() -> String:
	var me := global_position
	var right := _fwd.cross(Vector3.UP)
	for g in ["players", "vehicles", "traffic", "npc_cars"]:
		if g == "traffic" and _ignore_traffic_t > 0.0:
			continue
		if g == "vehicles" and _ignore_vehicles_t > 0.0:
			continue
		for n in get_tree().get_nodes_in_group(g):
			if n == self:
				continue
			var o := n as Node3D
			if o == null or not o.visible:
				continue
			var to := o.global_position - me
			to.y = 0.0
			var along := to.dot(_fwd)
			if along < front - 0.5 or along > front + STOP_DIST:
				continue
			if absf(to.dot(right)) < 2.1:
				return g
	return ""


# ======================================================================== following (clients)
func apply_net(ns: float, nv: float, nflags: int) -> void:
	_net_s = ns
	_net_v = nv
	_net_age = 0.0
	flags = nflags
	if not _have_net:
		_have_net = true
		s = ns


func client_step(delta: float) -> void:
	var total: float = TrafficCar.routes[route].total
	_net_age += delta
	var target := _net_s + _net_v * minf(_net_age, 0.6)
	var diff := wrap_diff(s, target, total)
	if absf(diff) > 30.0:
		s = fposmod(target, total)
	else:
		s = fposmod(s + _net_v * delta + diff * minf(1.0, delta * 3.0), total)
	speed_now = _net_v
	if flags == 2:
		_blocked_t += delta
	else:
		_blocked_t = 0.0
	_place(delta)


func _place(delta: float) -> void:
	var pos := TrafficCar.pos_on(route, s) + Vector3(0, 0.06, 0)
	var ahead := TrafficCar.pos_on(route, s + 3.0) - TrafficCar.pos_on(route, s - 3.0)
	ahead.y = 0.0
	if ahead.length() > 0.01:
		var nf := _fwd.lerp(ahead.normalized(), 1.0 if delta == 0.0 else minf(1.0, delta * 6.0))
		if nf.length() > 0.01:
			_fwd = nf.normalized()
	if _last != Vector3.INF and delta > 0.0:
		vel = (pos - _last) / delta
	_last = pos
	global_transform = Transform3D(Basis.looking_at(_fwd, Vector3.UP), pos)


func _process(delta: float) -> void:
	var stopped := speed_now < 0.5
	_blink += delta
	var on := stopped and fmod(_blink, 0.9) < 0.45
	if _doors[0] != null:
		_animate_model(delta, stopped, on)
	else:
		_door_open = move_toward(_door_open, 1.0 if stopped else 0.0, delta * 1.5)
		if _door:
			_door.scale.y = maxf(0.08, 1.0 - _door_open)
		for h in _hazards:
			h.visible = on
	if flags == 2 and _blocked_t > 2.0 and not _honked:
		honk(false)
	elif flags != 2:
		_honked = false


## Doors, wheels, lights and the "back doors here" ring of the Blender truck.
## The barn doors swing open on delivery stops, and when someone walks up to the back of a stopped
## truck (the robber opens them); they swing shut as soon as it drives off.
func _animate_model(delta: float, stopped: bool, blink_on: bool) -> void:
	_tick_vis += 1
	if _tick_vis % 10 == 0:
		_robbers_near = stopped and _player_near(rear_pos(), 4.5)
	var want_open := stopped and (flags == 1 or _robbers_near)
	_door_open = move_toward(_door_open, 1.0 if want_open else 0.0, delta * (1.3 if want_open else 2.2))
	var e := ease(_door_open, -1.8)   # in-out: a heavy door getting going, then settling
	(_doors[0] as Node3D).rotation.y = -e * DOOR_SWING
	(_doors[1] as Node3D).rotation.y = e * DOOR_SWING
	# wheels: roll with the speed, the front pair steers into bends
	var yaw_rate := _prev_fwd.signed_angle_to(_fwd, Vector3.UP) / maxf(delta, 0.001)
	_prev_fwd = _fwd
	var want_steer := clampf(atan(yaw_rate * 4.8 / maxf(absf(speed_now), 2.0)), -0.55, 0.55) if speed_now > 0.3 else _steer
	_steer = lerpf(_steer, want_steer, minf(1.0, delta * 6.0))
	_spin = fmod(_spin + speed_now * delta / 0.52, TAU)
	for i in _wheels.size():
		_wheels[i].rotation = Vector3(_spin, _steer if _wheel_front[i] else 0.0, 0.0)
	# lights: headlights + tail lights at night, brake lights while slowing/stopped, hazards when parked
	var state := 1 if Game.is_night() else 0
	if speed_now < _last_speed - 0.02 or (stopped and flags == 2):
		state |= 2
	if blink_on and (flags == 1 or _door_open > 0.05):
		state |= 4
	_last_speed = speed_now
	_set_lamps(state)
	# the gold ring behind a stopped, loaded truck (only for players who could rob it)
	if _marker:
		if not stopped:
			_marker.visible = false
		elif _tick_vis % 20 == 0:
			var lp := get_tree().get_first_node_in_group("local_player") as Node3D
			_marker.visible = lp != null and lp.global_position.distance_to(rear_pos()) < 30.0 \
				and String(lp.get("carrying")) == "" and crates_left() > 0
		if _marker.visible:
			var k := 1.0 + 0.08 * sin(_blink * 4.0)
			_marker.scale = Vector3(k, 0.12, k)


func _player_near(p: Vector3, dist: float) -> bool:
	for n in get_tree().get_nodes_in_group("players"):
		var q := (n as Node3D).global_position
		if Vector2(q.x - p.x, q.z - p.z).length() < dist and absf(q.y - p.y) < 3.0:
			return true
	return false


func honk(double: bool) -> void:
	_honked = true
	if DisplayServer.get_name() == "headless" or Settings.cl_bot:
		return
	var path := "res://assets/audio/sfx/car_horn_double.wav" if double else "res://assets/audio/sfx/car_horn.wav"
	if not ResourceLoader.exists(path):
		return
	if _horn == null:
		_horn = AudioStreamPlayer3D.new()
		_horn.bus = "SFX"
		_horn.unit_size = 10.0
		_horn.max_distance = 80.0
		_horn.pitch_scale = 0.8
		_horn.volume_db = -4.0
		add_child(_horn)
	_horn.stream = load(path)
	_horn.play()


func net_velocity() -> Vector3:
	return vel
