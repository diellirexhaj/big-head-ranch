class_name CarInterior
extends Node3D
## carint seat: the modelled cabin of ONE car - dashboard with needles that move, a steering wheel that turns
## (the driver's hands hold its rim), seats, door trims, floor, mirror, roof lamp. The models are made in Blender
## by script (art_src/scripts/car_interiors/, one GLB per car type in assets/models/car_interiors/ plus
## interiors.json with the few numbers the game needs).
##
## Cost rules:
## - A car nobody sits in shows its whole cabin as ONE mesh (all parts joined once per car type and shared by
##   every car of that type): one draw, one node, nothing per picture, nothing drawn beyond DRAW_DIST.
## - Only while somebody sits in it does the cabin exist in parts (wheel, needles, dial faces, door trims) and
##   this node works per picture - and only while the camera is near. A moment after the last rider got out
##   the parts are freed again.
## - Baked vertex colours, one shared material, no shadows cast, nothing sent over the network, nothing saved:
##   every PC reads the steering, speed and fuel that the car already shares.

const DIR := "res://assets/models/car_interiors/"
const DRAW_DIST := 28.0        # metres: farther away the cabin is not drawn (behind tinted glass nobody can tell)
const SMALL_DIST := 14.0       # metres: needles
const WORK_DIST := 36.0        # metres: farther from the camera the needles and the wheel stand still
const HAND_ANGLE := 58.0       # degrees from the top of the rim to each hand ("ten to two")
const HAND_FOLLOW := 65.0      # degrees the hands turn with the wheel; past that they slide along the rim
const DOME_TIME := 4.0         # seconds the roof lamp stays on after a door was used at night
const PARK_AFTER := 1.6        # seconds after the last rider left until the cabin is one mesh again
const SHADE_GAIN := 1.12       # (as typed colour: about a quarter more light)

static var _meta: Dictionary = {}
static var _meta_read := false
static var _mat: Material = null
static var _glow_mat: Material = null
static var _dome_mat: Material = null
static var _joined: Dictionary = {}   # car type -> ArrayMesh: the whole cabin as one mesh
static var _env_off := -1
## How many cabins are in parts right now (test tools read it).
static var live_count := 0

var veh: Vehicle
var info: Dictionary = {}
## Which cabin model this car shows: its type, or a variant of it ("bramble_worn" = Grandpa's old pickup).
var key := ""
## The steering wheel while the cabin is in parts (somebody inside), else null.
var wheel: Node3D
var wheel_r := 0.19
## Tours and showrooms: treat the car as driven (dials lit, needles live) although nobody sits in Game.seats.
var show_in_use := false
var _scene: PackedScene
var _parked: MeshInstance3D
var _live: Node3D
var _wheel_rest := Basis()
var _turn_max := 1.9
var _needles: Array = []       # [node, rest basis, from (rad), to (rad), kind]
var _glow: MeshInstance3D
var _dome: MeshInstance3D
var _dome_light: OmniLight3D
var _dash_light: OmniLight3D
var _turn := 0.0
var _val := {"speed": 0.0, "fuel": 0.0, "rev": 0.0}
var _lit := false
var _idle_t := 0.0
var _look_t := 0.0
var _near := true
var _speed_max := 160.0
var _floor_y := 0.0
var _dome_tw: Tween
var _dome_until := 0


# ============================================================================== data
static func meta() -> Dictionary:
	if not _meta_read:
		_meta_read = true
		var path := DIR + "interiors.json"
		if FileAccess.file_exists(path):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary:
				_meta = d
	return _meta


## Does this car type have a modelled cabin? (BHR_CARINT_OFF=1 in the environment = none, for before/after
## measurements: every car then shows the old box seats, exactly as before this seat.)
static func has(vtype: String) -> bool:
	if _env_off < 0:
		_env_off = 1 if OS.get_environment("BHR_CARINT_OFF") == "1" else 0
	return CarintExt.ON and _env_off == 0 and meta().has(vtype) and ResourceLoader.exists(DIR + vtype + ".glb")


## The cabin model a car shows. A variant "<type>_worn" (interiors.json: "of": <type>) is worn by a car that
## carries the haul seat's rust patches (a child "HaulRust" of its model): Grandpa's pickup until the garage
## restores it. Nothing is sent or saved for this: every PC sees the same rust and picks the same cabin.
static func key_of(v: Vehicle) -> String:
	var k := v.vtype
	if v.model != null and v.model.get_node_or_null(WORN_MARK) != null:
		var w := k + "_worn"
		if meta().has(w) and ResourceLoader.exists(DIR + w + ".glb"):
			return w
	return k


const WORN_MARK := "HaulRust"


## Faces of the body the cabin needs gone (the sports coupe carries its windows on a closed deck): a box in
## vehicle space, or {} for none. Read by Vehicle._split_glass through tri_cut().
static func body_cut(vtype: String) -> Dictionary:
	if not has(vtype):
		return {}
	var m: Dictionary = meta().get(vtype, {})
	var c: Variant = m.get("cut")
	return c if c is Dictionary else {}


## True when a body triangle (corners in vehicle space) is part of the deck that `cut` removes.
static func tri_cut(cut: Dictionary, a: Vector3, b: Vector3, c: Vector3) -> bool:
	var y := float(cut.get("y", 0.0))
	var x := float(cut.get("x", 0.0))
	var z: Array = cut.get("z", [0.0, 0.0])
	for p: Vector3 in [a, b, c]:
		if absf(p.y - y) > 0.012 or absf(p.x) > x or p.z < float(z[0]) or p.z > float(z[1]):
			return false
	return true


## One material for every cabin: the toon look, colours from the mesh.
static func material() -> Material:
	if _mat == null:
		_mat = _vertex_mat(0.0)
	return _mat


static func _vertex_mat(glow: float) -> Material:
	var m: Material = Toon.mat(Color.WHITE, 0.0).duplicate()
	if m is ShaderMaterial:
		var sm := m as ShaderMaterial
		sm.set_shader_parameter("use_vertex_color", true)
		sm.set_shader_parameter("rim_strength", 0.0)
		# a cabin lies in the shade of its own roof: lift the shade so the shapes keep their tones
		sm.set_shader_parameter("albedo", Color(SHADE_GAIN, SHADE_GAIN, SHADE_GAIN))
		sm.set_shader_parameter("shadow_lift", 0.16)
		if glow > 0.0:
			sm.set_shader_parameter("emission_from_color", true)
			sm.set_shader_parameter("emission_strength", glow)
	elif m is StandardMaterial3D:
		(m as StandardMaterial3D).vertex_color_use_as_albedo = true
	return m


## Dials and displays at night (shared by all cars whose dash is lit).
static func glow_material() -> Material:
	if _glow_mat == null:
		_glow_mat = _vertex_mat(0.5)
	return _glow_mat


static func dome_material() -> Material:
	if _dome_mat == null:
		_dome_mat = _vertex_mat(1.6)
	return _dome_mat


## The whole cabin of a car type as one mesh, needles at rest (made once, shared by all cars of the type).
static func joined_mesh(vtype: String, ps: PackedScene) -> ArrayMesh:
	if _joined.has(vtype):
		return _joined[vtype]
	var inst := ps.instantiate() as Node3D
	var st := SurfaceTool.new()
	var dials: Dictionary = (meta().get(vtype, {}) as Dictionary).get("dials", {})
	var any := false
	for n in Toon._all_meshes(inst):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var xf := Vehicle._rel_xform(mi, inst)
		var nm := String(mi.name)
		if nm.begins_with("needle_") and dials.has(nm.trim_prefix("needle_")):
			var sw: Array = dials[nm.trim_prefix("needle_")]
			xf = Transform3D(xf.basis * Basis(Vector3.BACK, deg_to_rad(float(sw[0]))), xf.origin)
		for s in mi.mesh.get_surface_count():
			st.append_from(mi.mesh, s, xf)
			any = true
	inst.free()
	var mesh: ArrayMesh = st.commit() if any else null
	_joined[vtype] = mesh
	return mesh


# ============================================================================== the body's inner lining
## The inside of the body (roof, pillars, walls round the cabin) in the cabin's own two tones instead of the
## old near-black: [above the window sill, below it]. Types not listed: bare painted metal, light and mid grey.
const LINING := {
	"bramble": ["#d6cfb6", "#b9b28f"], "zephyr": ["#6a6d78", "#4d505a"], "hauler": ["#c2c3c0", "#8a8f99"],
	"comet": ["#d9d1c0", "#8f7b66"], "woolly": ["#c4c0ab", "#737a63"], "puddle": ["#e2dac2", "#cbc2a8"],
	"snowdrift": ["#c8c9c5", "#868b96"], "flatbed": ["#d6cfb6", "#b9b28f"], "jamboree": ["#e6dfc9", "#b9b4a2"],
	"tumbleweed": ["#c9cbc6", "#8d9198"],
}
const LINING_BARE := ["#a9acb2", "#7b7f86"]
static var _lining: Dictionary = {}   # car type -> the lining mesh with its tones (made once, shared)


## Called by Vehicle._build_cabin for a car with a modelled cabin: the lining gets the cabin's tones.
static func dress_lining(v: Vehicle, body: MeshInstance3D, shell: MeshInstance3D) -> void:
	if v == null or shell == null or shell.mesh == null or not has(v.vtype):
		return
	if not _lining.has(v.vtype):
		var arr := (shell.mesh as ArrayMesh).surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var to_v := Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * v.mscale), Vector3.ZERO) * Vehicle._rel_xform(body, v.model)
		var door: Dictionary = (meta().get(v.vtype, {}) as Dictionary).get("door", {})
		var sill := float((door.get("y", [0.0, 1.0]) as Array)[1])
		var tones: Array = LINING.get(v.vtype, LINING_BARE)
		var hi := Color(String(tones[0])).srgb_to_linear()   # (the cabin meshes carry linear colours)
		var lo := Color(String(tones[1])).srgb_to_linear()
		var cols := PackedColorArray()
		cols.resize(verts.size())
		for t in range(0, verts.size() - 2, 3):   # one tone per triangle: crisp edges
			var y := (to_v * ((verts[t] + verts[t + 1] + verts[t + 2]) / 3.0)).y
			var c := hi if y > sill - 0.03 else lo
			cols[t] = c
			cols[t + 1] = c
			cols[t + 2] = c
		arr[Mesh.ARRAY_COLOR] = cols
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_lining[v.vtype] = m
	shell.mesh = _lining[v.vtype]
	shell.material_override = material()


# ============================================================================== building
## Called once by Vehicle._build_model(), last (after the body was measured for its collision box).
static func attach(v: Vehicle) -> CarInterior:
	if v == null or v.model == null or not has(v.vtype):
		return null
	var k := key_of(v)
	var ps: Variant = load(DIR + k + ".glb")
	if not (ps is PackedScene):
		return null
	# the cabin is laid out in vehicle space (metres, -Z forward) and rides on the leaning body
	var room := v.model.get_node_or_null("Cabin") as Node3D
	if room == null:
		room = Node3D.new()
		room.name = "Cabin"
		v.model.add_child(room)
		room.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * v.mscale), Vector3.ZERO).affine_inverse()
	var ci := CarInterior.new()
	ci.name = "Interior"
	ci.veh = v
	ci.key = k
	ci.info = meta().get(k, {})
	ci._scene = ps
	room.add_child(ci)
	ci._setup()
	# the rust patches come and go (Grandpa's pickup, the garage): the cabin follows (signals, no polling)
	v.model.child_entered_tree.connect(ci._on_model_child)
	v.model.child_exiting_tree.connect(ci._on_model_child)
	return ci


func _on_model_child(n: Node) -> void:
	if n.name == WORN_MARK:
		_refresh_key.call_deferred()


## Shows the cabin model key_of() asks for now (a variant appeared or went away).
func _refresh_key() -> void:
	if veh == null or not is_instance_valid(veh):
		return
	var k := key_of(veh)
	if k == key:
		return
	var ps: Variant = load(DIR + k + ".glb")
	if not (ps is PackedScene):
		return
	var was_live := _live != null
	if was_live:
		_live.queue_free()
		_live = null
		live_count -= 1
	key = k
	info = meta().get(k, {})
	_read_info()
	_scene = ps
	_parked.mesh = joined_mesh(k, _scene)
	_parked.visible = true
	_lit = false
	if was_live:
		live()


func _setup() -> void:
	_read_info()
	_parked = MeshInstance3D.new()
	_parked.name = "Parked"
	_parked.mesh = joined_mesh(key, _scene)
	_dress(_parked, DRAW_DIST)
	add_child(_parked)
	set_process(false)


func _read_info() -> void:
	var w: Dictionary = info.get("wheel", {})
	wheel_r = float(w.get("r", 0.19))
	_turn_max = deg_to_rad(float(w.get("turn_deg", 110.0)))
	_speed_max = float(info.get("speed_max_kmh", 160.0))
	var door: Dictionary = info.get("door", {})
	var dy: Array = door.get("y", [0.0, 1.0])
	_floor_y = float(dy[0])


func _dress(mi: MeshInstance3D, far: float) -> void:
	var dist := far * Settings.view_scale()
	mi.material_override = material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = dist
	mi.visibility_range_end_margin = dist * 0.08
	mi.add_to_group("no_draw_lod")


## The cabin in parts (made when first needed): the node that holds "static", "wheel", "needle_*", "door_l" ...
func live() -> Node3D:
	if _live != null:
		return _live
	_live = _scene.instantiate() as Node3D
	_live.name = "Live"
	add_child(_live)
	live_count += 1
	for n in Toon._all_meshes(_live):
		_dress(n as MeshInstance3D, SMALL_DIST if String(n.name).begins_with("needle_") else DRAW_DIST)
	wheel = _live.find_child("wheel", true, false) as Node3D
	if wheel:
		_wheel_rest = wheel.transform.basis
	_needles.clear()
	var dials: Dictionary = info.get("dials", {})
	for kind: String in dials:
		var nd := _live.find_child("needle_" + kind, true, false) as Node3D
		var sw: Array = dials[kind]
		if nd == null or sw.size() < 2:
			continue
		_needles.append([nd, nd.transform.basis, deg_to_rad(float(sw[0])), deg_to_rad(float(sw[1])), kind])
	_glow = _live.find_child("glow", true, false) as MeshInstance3D
	_dome = _live.find_child("dome", true, false) as MeshInstance3D
	_parked.visible = false
	_turn = 0.0
	_val = {"speed": 0.0, "fuel": 0.0, "rev": 0.0}
	_show(0.0, true)
	return _live


func _park() -> void:
	if _live != null:
		_live.queue_free()
		_live = null
		live_count -= 1
	wheel = null
	_needles.clear()
	_glow = null
	_dome = null
	_parked.visible = true
	if _dash_light:
		_dash_light.visible = false
	_lit = false
	set_process(false)


func _exit_tree() -> void:
	if _live != null:
		live_count -= 1
		_live = null


# ============================================================================== what others ask
## Height of free room under a seat (seat surface down to the cabin floor), metres; -1 = not a cabin seat.
func legroom(seat_i: int) -> float:
	var fit: Array = veh.def.get("seat_fit", Vehicle.SEAT_FIT.get(veh.vtype, []))
	if seat_i < 0 or seat_i >= fit.size() or fit.is_empty():
		return -1.0
	if absf(float(fit[seat_i][1]) - float(fit[0][1])) > 0.06:
		return -1.0   # riders on a load bed
	return float(fit[seat_i][1]) - _floor_y


## Where a hand holds the rim (world space). side 0 = left hand, 1 = right hand.
## The hands go round with the wheel up to HAND_FOLLOW degrees; at full lock they stay there and the rim slides
## through them (a driver shuffles the wheel - no arm reaches round to the bottom of it).
func grip_point(side: int) -> Vector3:
	if wheel == null:
		return global_position
	var turn := clampf(_turn, -deg_to_rad(HAND_FOLLOW), deg_to_rad(HAND_FOLLOW))
	var a := deg_to_rad(90.0 + (HAND_ANGLE if side == 0 else -HAND_ANGLE)) + turn
	# the wheel as it stands straight (its parent's frame and the rest basis), the hands turned by `turn` on it
	var rest := (wheel.get_parent() as Node3D).global_transform * Transform3D(_wheel_rest, wheel.position)
	# the wrist sits just outside the rim and a little toward the driver, so the closed fingers lie on the rim
	return rest * (Vector3(cos(a), sin(a), 0.0) * (wheel_r + 0.02) + Vector3(0, 0, 0.045))


## How far the steering wheel is turned right now (radians, + = left).
func wheel_turn() -> float:
	return _turn


## Somebody got in or out (called by Vehicle.on_seats_changed on every PC).
func seats_changed() -> void:
	_idle_t = 0.0
	live()
	set_process(true)
	if Game.is_night():
		_dome_on()


func _in_use() -> bool:
	if show_in_use:
		return true
	var riders: Array = Game.seats.get(String(veh.name), [])
	for id in riders:
		if int(id) != 0:
			return true
	return false


# ============================================================================== per picture, only while in use
func _process(delta: float) -> void:
	if veh == null or not is_instance_valid(veh) or _live == null:
		set_process(false)
		return
	var used := _in_use()
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.3
		var cam := get_viewport().get_camera_3d()
		_near = cam == null or cam.global_position.distance_squared_to(global_position) < WORK_DIST * WORK_DIST
		var lit := used and (veh.lights_on or (veh.lamp_bits & 2) != 0 or Game.is_night())
		if lit != _lit:
			_lit = lit
			_apply_lit()
	if not used:
		# nobody inside: the needles fall, the wheel centres, then the cabin is one sleeping mesh again
		_idle_t += delta
		_show(delta, false)
		if _idle_t > PARK_AFTER and Time.get_ticks_msec() >= _dome_until:
			_park()
		return
	_idle_t = 0.0
	if _near:
		_show(delta, false)


## Puts the wheel and the needles where the car's own numbers say. settle = jump to the resting values.
func _show(delta: float, settle: bool) -> void:
	var st := 0.0
	var want := {"speed": 0.0, "fuel": 0.0, "rev": 0.0}
	if not settle:
		st = clampf(veh.steer / maxf(float(veh.def.get("steer", 0.55)), 0.1), -1.0, 1.0)
		if _idle_t <= 0.0:
			want.speed = clampf(veh.net_velocity().length() * 3.6 / _speed_max, 0.0, 1.0)
			want.fuel = clampf(veh.fuel, 0.0, 1.0)
			want.rev = clampf(0.12 + veh._rpm * 0.8, 0.0, 1.0)
	var k := 1.0 if settle else 1.0 - exp(-12.0 * delta)
	var kn := 1.0 if settle else 1.0 - exp(-7.0 * delta)
	_turn = lerpf(_turn, st * _turn_max, k)
	if wheel:
		wheel.transform.basis = _wheel_rest * Basis(Vector3.BACK, _turn)
	for nd: Array in _needles:
		var kind: String = nd[4]
		_val[kind] = lerpf(float(_val[kind]), float(want[kind]), kn)
		(nd[0] as Node3D).transform.basis = (nd[1] as Basis) * Basis(Vector3.BACK, lerpf(float(nd[2]), float(nd[3]), float(_val[kind])))


func _apply_lit() -> void:
	if _glow:
		_glow.material_override = glow_material() if _lit else material()
	# a faint glow from the dials on the driver's hands, only in the car this player sits in
	var mine := false
	var lp := get_tree().get_first_node_in_group("local_player") as Player
	if lp and lp.seat_vehicle == veh:
		mine = true
	if _lit and mine and Game.is_night():
		if _dash_light == null:
			_dash_light = OmniLight3D.new()
			_dash_light.light_color = Color(1.0, 0.84, 0.6)
			_dash_light.light_energy = 0.22
			_dash_light.omni_range = 1.5
			_dash_light.shadow_enabled = false
			var g: Array = info.get("dash_glow", [0.0, 1.0, -0.5])
			_dash_light.position = Vector3(float(g[0]), float(g[1]), float(g[2]))
			add_child(_dash_light)
		_dash_light.visible = true
	elif _dash_light:
		_dash_light.visible = false


## The roof lamp: comes on dimly when a door is used at night and fades out by itself.
func _dome_on() -> void:
	if _dome_light == null:
		_dome_light = OmniLight3D.new()
		_dome_light.light_color = Color(1.0, 0.9, 0.72)
		_dome_light.omni_range = 2.6
		_dome_light.shadow_enabled = false
		var d: Array = info.get("dome", [0.0, 1.6, 0.0])
		_dome_light.position = Vector3(float(d[0]), float(d[1]), float(d[2]))
		add_child(_dome_light)
	if _dome_tw and _dome_tw.is_valid():
		_dome_tw.kill()
	_dome_light.visible = true
	_dome_light.light_energy = 0.55
	if _dome:
		_dome.material_override = dome_material()
	_dome_until = Time.get_ticks_msec() + int((DOME_TIME + 1.3) * 1000.0)
	_dome_tw = create_tween()
	_dome_tw.tween_interval(DOME_TIME)
	_dome_tw.tween_property(_dome_light, "light_energy", 0.0, 1.2)
	_dome_tw.tween_callback(_dome_off)


func _dome_off() -> void:
	if _dome_light:
		_dome_light.visible = false
	if _dome != null and is_instance_valid(_dome):
		_dome.material_override = material()
