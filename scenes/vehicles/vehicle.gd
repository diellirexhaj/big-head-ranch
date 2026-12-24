class_name Vehicle
extends RigidBody3D
## Arcade raycast car: 4 suspension rays, slip-based tire grip with a friction circle,
## easy drifts (rear grip drops with slip + handbrake), burnouts, weight transfer,
## per-car centre of mass for tipping, flip-back, fuel. Owned by its driver (host when empty).

## Smooth view of a car someone else drives (see "network" at the bottom of this file).
## false = the old behaviour, untouched.
const NET_SMOOTH := true
const NET_DELAY := 0.1          # a car driven by someone else is shown this many seconds in the past
const NET_EXTRAP := 0.25        # no news: it carries on along its last speed for at most this long
const NET_TICK_MASK := 0x0FFFFFFF
const MODEL_SCALE := 1.6
const SEND_FAST := 1.0 / 30.0
const SEND_SLOW := 0.5
const INTERP_DELAY := 0.1
const DRIFT_CATCH := 9.0
const TC_FLOOR := 1.0  # traction control OFF (1.0); 0.45 = on: steadier full-throttle bends but ~20% slower launch - see docs/detail_check/drive_handover.md
const SURFACE_GRIP := {"asphalt": 1.0, "dirt": 0.85, "snow": 0.72, "ice": 0.32, "default": 0.8}

var vtype: String = ""
var def: Dictionary = {}
var upgrades: Dictionary = {}
var _kits: Node3D
var color: Color = Color.RED
var fuel: float = 1.0
var interact_radius := 4.0

var model: Node3D
var wheels: Array = []  # {node, pos(body), front, left, radius, compression, spin, steer_node, last_len, grounded, slip}
var wheel_radius := 0.48
var _half_w := 1.0
var _length := 4.0
var steer := 0.0
var throttle := 0.0
var brake := 0.0
var handbrake := false
var is_burnout := false
var _burn_t := 0.0
var _spray_t := 0.0
var _trk_last: Array = []
var _trk_t := 0.0
var drift_amount := 0.0
var upside_t := 0.0
var headlights: Array = []
var lights_on := false
var smoke: Array = []
var cargo_root: Node3D
var _send_t := 0.0
var _snaps: Array = []
var _net_v := Vector3.ZERO
var _fuel_report_t := 0.0
var _engine: AudioStreamPlayer3D
var _engine_pb: AudioStreamGeneratorPlayback
var _engine_phase := 0.0
var _rpm := 0.0
var _horn_t := 0.0
var bot_input: Dictionary = {}
var test_input: Dictionary = {}:  # dev test track (VehicleLab): t, b, s, hb
	set(v):
		test_input = v
		if resting and not v.is_empty():
			_rest_end()   # a test puts its foot down: a resting car is back at work at once
var drift_score := 0.0
var _drift_idle := 0.0
var parked := true
var mscale := MODEL_SCALE
var _vis_prev_v := Vector3.ZERO
var _vis_acc := Vector3.ZERO
var _tilt := Vector2.ZERO      # x = pitch, y = roll
var _tilt_v := Vector2.ZERO
var _sq := 0.0
var _sq_v := 0.0


func setup(vname: String, type: String, col: Color, xform: Transform3D, fuel_level: float) -> void:
	_nc_read_flags()
	name = vname
	vtype = type
	def = Defs.VEHICLES[type]
	color = col
	fuel = fuel_level
	mass = float(def.mass)
	collision_layer = 4
	collision_mask = 1 | 2 | 4 | 8
	continuous_cd = true
	can_sleep = true
	angular_damp = 0.4
	linear_damp = 0.0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.4
	pm.bounce = 0.05
	physics_material_override = pm
	_build_model()
	set_paint(col)
	_apply_kit_visuals()  # snow cap on the roof (+ upgrade parts once bought)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, float(def.com_y) + 0.28, 0)
	global_transform = xform
	add_to_group("vehicles")
	add_to_group("interactable")
	set_multiplayer_authority(1)
	_rest_setup()
	_update_freeze()
	_setup_audio()


func _build_model() -> void:
	mscale = float(def.get("scale", MODEL_SCALE))
	model = Toon.model(def.model)
	var body_aabb := AABB(Vector3(-0.75, 0.2, -1.3), Vector3(1.5, 1.1, 2.6))
	if model == null:
		model = Node3D.new()
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.4, 0.8, 2.6)
		box.mesh = bm
		box.position = Vector3(0, 0.75, 0)
		model.add_child(box)
	model.scale = Vector3.ONE * mscale
	model.rotation.y = PI
	add_child(model)
	Toon.apply(model, 0.0)
	_find_paint()
	_build_cabin()
	for hn in def.get("hide", []):
		var hnode := model.find_child(str(hn), true, false) as Node3D
		if hnode:
			hnode.visible = false
			hnode.name = "hidden_" + hnode.name
	VehicleExtras.attach(self)  # see-through glass, lamp / tail / party-bulb glow on project-made models
	# wheels: true centre and radius come from each wheel mesh's bounds
	var names := ["wheel-front-left", "wheel-front-right", "wheel-back-left", "wheel-back-right"]
	var wheel_nodes: Array = []
	var radii: Array = []
	for i in names.size():
		var wn := model.find_child(names[i], true, false) as Node3D
		var front := i < 2
		var left := i % 2 == 0
		var center_model: Vector3
		var radius := 0.3
		if wn:
			var rel := _rel_xform(wn, model)
			var waabb := AABB(Vector3(-0.15, -0.3, -0.3), Vector3(0.3, 0.6, 0.6))
			if wn is MeshInstance3D and (wn as MeshInstance3D).mesh:
				waabb = (wn as MeshInstance3D).mesh.get_aabb()
			center_model = rel * waabb.get_center()
			radius = maxf(waabb.size.y * 0.5, 0.12)
			var pivot := Node3D.new()
			pivot.name = "WheelPivot%d" % i
			model.add_child(pivot)
			pivot.position = center_model
			wn.get_parent().remove_child(wn)
			pivot.add_child(wn)
			wn.transform = Transform3D(rel.basis, rel.origin - center_model)
			wheel_nodes.append(wn)
			wheels.append({"node": pivot, "rest_y": center_model.y, "px": center_model.x, "pz": center_model.z, "py": center_model.y, "front": front, "left": left})
		else:
			var lay: Array = def.get("wheel_layout", [0.6, 0.85, 0.3])
			radius = float(lay[2])
			var x: float = float(lay[0]) if left else -float(lay[0])
			var z: float = float(lay[1]) if front else -float(lay[1])
			center_model = Vector3(x, radius, z)
			var pivot2 := Node3D.new()
			model.add_child(pivot2)
			pivot2.position = center_model
			var wm := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.3
			cm.bottom_radius = 0.3
			cm.height = 0.25
			wm.mesh = cm
			wm.rotation.z = PI * 0.5
			wm.material_override = Toon.mat(Color(0.15, 0.15, 0.18), 0.0)
			wm.visible = not def.get("hidden_wheels", false)
			pivot2.add_child(wm)
			wheels.append({"node": pivot2, "rest_y": center_model.y, "px": center_model.x, "pz": center_model.z, "py": center_model.y, "front": front, "left": left})
		radii.append(radius)
	# body bounds = every visible non-wheel mesh
	var first := true
	for mi in Toon._all_meshes(model):
		var m := mi as MeshInstance3D
		if m.mesh == null or wheel_nodes.has(m) or not m.is_visible_in_tree() or String(m.name).begins_with("hidden_"):
			continue
		var a := _rel_xform(m, model) * m.mesh.get_aabb()
		if first:
			body_aabb = a
			first = false
		else:
			body_aabb = body_aabb.merge(a)
	for i in wheels.size():
		var center_model: Vector3 = Vector3(wheels[i].node.position)
		var radius: float = radii[i]
		var body_pos := Basis(Vector3.UP, PI) * (center_model * mscale)
		wheels[i].pos = body_pos
		wheels[i].radius = radius * mscale
		wheels[i].comp = 0.0
		wheels[i].last_len = -1.0
		wheels[i].grounded = false
		wheels[i].spin = 0.0
		wheels[i].slip = 0.0
		wheels[i].surface = "default"
	wheel_radius = float(radii.max()) * mscale
	# collision box from the body mesh, raised for ground clearance
	var size := body_aabb.size * mscale
	var center := Basis(Vector3.UP, PI) * (body_aabb.get_center() * mscale)
	var bottom := maxf(body_aabb.position.y * mscale, wheel_radius * 0.9)
	var top := (body_aabb.position.y + body_aabb.size.y) * mscale
	var cs := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(size.x * 0.96, maxf(top - bottom, 0.5), size.z * 0.98)
	cs.shape = box_shape
	cs.position = Vector3(center.x, (top + bottom) * 0.5, center.z)
	add_child(cs)
	_half_w = size.x * 0.5
	_length = size.z
	# headlights
	for side in [-1, 1]:
		var sl := SpotLight3D.new()
		sl.position = Vector3(side * _half_w * 0.6, bottom + 0.35, -_length * 0.5)
		sl.rotation.x = -0.12
		sl.spot_range = 30.0
		sl.spot_angle = 32.0
		sl.light_energy = 3.0
		sl.light_color = Color(1.0, 0.95, 0.8)
		sl.visible = false
		sl.shadow_enabled = false
		add_child(sl)
		headlights.append(sl)
	# smoke at rear wheels
	for i in [2, 3]:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.amount = 24
		p.lifetime = 1.1
		p.local_coords = false
		var sm := SphereMesh.new()
		sm.radius = 0.35
		sm.height = 0.7
		sm.radial_segments = 8
		sm.rings = 4
		p.mesh = sm
		var smoke_mat := StandardMaterial3D.new()
		smoke_mat.albedo_color = Color(0.95, 0.95, 0.97, 0.55)
		smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		p.material_override = smoke_mat
		p.direction = Vector3(0, 1, 0.3)
		p.spread = 35.0
		p.initial_velocity_min = 0.6
		p.initial_velocity_max = 1.6
		p.gravity = Vector3(0, 0.6, 0)
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.4
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.4))
		curve.add_point(Vector2(1, 1.6))
		p.scale_amount_curve = curve
		p.position = wheels[i].pos + Vector3(0, -wheel_radius * 0.6, 0)
		add_child(p)
		smoke.append(p)
	# cargo rides on the body model (so it leans and bounces with it) but is laid out in vehicle space
	cargo_root = Node3D.new()
	cargo_root.name = "Cargo"
	model.add_child(cargo_root)
	cargo_root.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * mscale), Vector3.ZERO).affine_inverse()
	# --- carint seat --- the modelled cabin (null for a type without one); added last, after the body was
	# measured for its collision box, so it can never change how the car drives
	interior = CarInterior.attach(self)


static var _paint_cache: Dictionary = {}
var _paint_meshes: Array = []
var _paint_from := Color(0, 0, 0, 0)


## Work out which palette color is this model's paint (largest saturated area on the body) once per model.
func _find_paint() -> void:
	var body := model.find_child("body", true, false) as MeshInstance3D
	if body == null:
		for mi in Toon._all_meshes(model):
			if not String(mi.name).begins_with("wheel"):
				body = mi
				break
	if body == null or body.mesh == null:
		return
	_paint_meshes = [body]
	var key: String = def.model
	if _paint_cache.has(key):
		_paint_from = _paint_cache[key]
		return
	var src := body.mesh.surface_get_material(0)
	if not (src is BaseMaterial3D) or (src as BaseMaterial3D).albedo_texture == null:
		# flat-colored model (our snowmobile): paint the material named "paint"
		_paint_cache[key] = Color(0, 0, 0, 0)
		return
	var img := (src as BaseMaterial3D).albedo_texture.get_image()
	if img == null:
		return
	if img.is_compressed():
		img.decompress()
	var arrays := body.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var bins: Dictionary = {}
	var tri_count := idx.size() / 3 if idx.size() > 0 else verts.size() / 3
	var step := maxi(1, tri_count / 3000)
	var w := img.get_width()
	var h := img.get_height()
	for t in range(0, tri_count, step):
		var a := idx[t * 3] if idx.size() > 0 else t * 3
		var b := idx[t * 3 + 1] if idx.size() > 0 else t * 3 + 1
		var c := idx[t * 3 + 2] if idx.size() > 0 else t * 3 + 2
		var area := (verts[b] - verts[a]).cross(verts[c] - verts[a]).length() * 0.5
		var uv := (uvs[a] + uvs[b] + uvs[c]) / 3.0
		var col := img.get_pixel(clampi(int(fposmod(uv.x, 1.0) * w), 0, w - 1), clampi(int(fposmod(uv.y, 1.0) * h), 0, h - 1))
		if col.s < 0.3 or col.v < 0.25:
			continue
		var q := Color(snappedf(col.r, 0.0625), snappedf(col.g, 0.0625), snappedf(col.b, 0.0625))
		bins[q] = float(bins.get(q, 0.0)) + area
	var best := Color(0, 0, 0, 0)
	var best_a := 0.0
	for k in bins:
		if float(bins[k]) > best_a:
			best_a = bins[k]
			best = k
	_paint_cache[key] = best
	_paint_from = best


## --- see-through windows + a cabin you can look into -----------------------------------------
## The car-kit bodies are one closed shell with the windows painted on as pale panels. We cut those
## panels out into real tinted glass, line the shell with a dark inside (so you look into a cabin, not
## a hollow toy) and add simple seats and a dashboard. First person then sits behind a windscreen with
## pillars, a roof and a dash instead of floating over a bare bonnet.
const GLASS_UV := Rect2(32.0 / 512.0, 384.0 / 512.0, 32.0 / 512.0, 128.0 / 512.0)  # the glass swatch of the car-kit palette
const GLASS_SHADER := "res://shaders/toon/car_glass.gdshader"
const CABIN_DARK := Color(0.15, 0.16, 0.2)
const CABIN_SEAT := Color(0.27, 0.23, 0.22)
const CABIN_DASH := Color(0.2, 0.21, 0.26)
const LAMP_HEAD_UV := Rect2(96.0 / 512.0, 384.0 / 512.0, 32.0 / 512.0, 128.0 / 512.0)  # yellow headlamp swatch
const LAMP_TAIL_UV := Rect2(160.0 / 512.0, 384.0 / 512.0, 32.0 / 512.0, 128.0 / 512.0)  # red tail lamp swatch
const LAMP_LIFT := 0.008  # model units the glowing copy sits above the paint
const LAMP_HEAD_OFF := Color("#ffd534")  # the car-kit palette lamp colours (shown on a repainted car)
const LAMP_TAIL_OFF := Color("#e74e3e")
static var _cabin_cache: Dictionary = {}
static var _glass_mat: Material = null
static var _lamp_mats: Dictionary = {}
var has_cabin := false
var interior: CarInterior = null   # --- carint seat --- scripts/ext/carint/car_interior.gd
## Lamps every player sees (sent with the 30 Hz state): 1 = braking, 2 = lights on, 4 = burnout.
var lamp_bits := 0
var _lamp_head: MeshInstance3D
var _lamp_tail: MeshInstance3D
var _brake_glow: OmniLight3D
var _lamp_shown := -1
var _hold := true  # auto-hold: stands still on a slope until the driver first touches a pedal
var _hold_t := 0.0
var _hold_at := Vector3.INF  # where a held vehicle stands; INF = not standing yet
const HOLD_SPRING := 80.0  # how firmly a held vehicle is pulled back to that spot (per kg, per metre)
const STOP_PAUSE := 0.35  # braking to a stop: the car stands this long before the same key starts reversing
var _stop_pause := 0.0
var _pedal_b := 0.0  # brake key as pressed (the brake value itself is cleared during the stop pause)


static func glass_material() -> Material:
	if _glass_mat == null:
		_glass_mat = Toon.glass_mat()  # one shared glass look for every vehicle (shaders/toon/car_glass.gdshader)
	return _glass_mat


## Split one palette-textured body mesh into {body, glass, shell} (cached per model file by the caller).
## --- carint seat --- cut + to_vehicle: body faces a modelled cabin needs gone (CarInterior.body_cut).
static func _split_glass(mesh: Mesh, cut: Dictionary = {}, to_vehicle := Transform3D()) -> Dictionary:
	if mesh == null or mesh.get_surface_count() != 1:
		return {}
	var src := mesh.surface_get_material(0)
	if not (src is BaseMaterial3D) or (src as BaseMaterial3D).albedo_texture == null:
		return {}
	var arr := mesh.surface_get_arrays(0)
	if arr[Mesh.ARRAY_VERTEX] == null or arr[Mesh.ARRAY_NORMAL] == null or arr[Mesh.ARRAY_TEX_UV] == null:
		return {}
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx := PackedInt32Array()
	if arr[Mesh.ARRAY_INDEX] != null:
		idx = arr[Mesh.ARRAY_INDEX]
	else:
		idx.resize(verts.size())
		for i in verts.size():
			idx[i] = i
	var keep := PackedInt32Array()
	var gv := PackedVector3Array()
	var gn := PackedVector3Array()
	var sv := PackedVector3Array()
	var sn := PackedVector3Array()
	var hv := PackedVector3Array()  # headlamp overlay
	var hn := PackedVector3Array()
	var tv := PackedVector3Array()  # tail lamp overlay
	var tn := PackedVector3Array()
	for t in range(0, idx.size() - 2, 3):
		var a := idx[t]
		var b := idx[t + 1]
		var c := idx[t + 2]
		var uv := (uvs[a] + uvs[b] + uvs[c]) / 3.0
		uv = Vector2(fposmod(uv.x, 1.0), fposmod(uv.y, 1.0))
		if GLASS_UV.has_point(uv):
			gv.append(verts[a]); gv.append(verts[b]); gv.append(verts[c])
			gn.append(norms[a]); gn.append(norms[b]); gn.append(norms[c])
		elif not cut.is_empty() and CarInterior.tri_cut(cut, to_vehicle * verts[a], to_vehicle * verts[b], to_vehicle * verts[c]):
			continue   # --- carint seat --- a deck that would lie across the cabin
		else:
			keep.append(a); keep.append(b); keep.append(c)
			# the inside lining: same triangle, turned to face inward
			sv.append(verts[a]); sv.append(verts[c]); sv.append(verts[b])
			sn.append(-norms[a]); sn.append(-norms[c]); sn.append(-norms[b])
			# painted lamps: a copy that sits a hair above the paint and lights up
			# (lifted along the true face normal: the stored normals are not always square to the face)
			var is_head := LAMP_HEAD_UV.has_point(uv)
			if is_head or LAMP_TAIL_UV.has_point(uv):
				var fn := (verts[c] - verts[a]).cross(verts[b] - verts[a]).normalized()
				for vi: int in [a, b, c]:
					if is_head:
						hv.append(verts[vi] + fn * LAMP_LIFT)
						hn.append(fn)
					else:
						tv.append(verts[vi] + fn * LAMP_LIFT)
						tn.append(fn)
	if gv.is_empty() or keep.is_empty():
		return {}
	var body_arr := arr.duplicate()
	body_arr[Mesh.ARRAY_INDEX] = keep
	var body_mesh := ArrayMesh.new()
	body_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, body_arr)
	body_mesh.surface_set_material(0, src)
	var ga: Array = []
	ga.resize(Mesh.ARRAY_MAX)
	ga[Mesh.ARRAY_VERTEX] = gv
	ga[Mesh.ARRAY_NORMAL] = gn
	var glass_mesh := ArrayMesh.new()
	glass_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ga)
	var sa: Array = []
	sa.resize(Mesh.ARRAY_MAX)
	sa[Mesh.ARRAY_VERTEX] = sv
	sa[Mesh.ARRAY_NORMAL] = sn
	var shell_mesh := ArrayMesh.new()
	shell_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sa)
	var out := {"body": body_mesh, "glass": glass_mesh, "shell": shell_mesh, "gv": gv, "gn": gn}
	for lamp: Array in [["head", hv, hn], ["tail", tv, tn]]:
		if (lamp[1] as PackedVector3Array).is_empty():
			continue
		var la: Array = []
		la.resize(Mesh.ARRAY_MAX)
		la[Mesh.ARRAY_VERTEX] = lamp[1]
		la[Mesh.ARRAY_NORMAL] = lamp[2]
		var lamp_mesh := ArrayMesh.new()
		lamp_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, la)
		out[lamp[0]] = lamp_mesh
	return out


func _build_cabin() -> void:
	if _paint_meshes.is_empty() or def.get("no_cabin", false):
		return
	var body := _paint_meshes[0] as MeshInstance3D
	if body == null or body.mesh == null:
		return
	var key: String = def.model
	if not _cabin_cache.has(key):
		# --- carint seat --- (the two extra arguments)
		_cabin_cache[key] = _split_glass(body.mesh, CarInterior.body_cut(vtype),
			Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * mscale), Vector3.ZERO) * _rel_xform(body, model))
	var parts: Dictionary = _cabin_cache[key]
	if parts.is_empty():
		return
	has_cabin = true
	var over := body.get_surface_override_material(0)
	body.mesh = parts.body
	body.set_surface_override_material(0, over)
	var glass := MeshInstance3D.new()
	glass.name = "Glass"
	glass.mesh = parts.glass
	glass.material_override = glass_material()
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(glass)
	Toon.fit_glass(glass, (parts.glass as Mesh).get_aabb(), 0.08)  # camera in the cabin = clear glass
	var shell := MeshInstance3D.new()
	shell.name = "CabinLining"
	shell.mesh = parts.shell
	shell.material_override = Toon.mat(CABIN_DARK, 0.0)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(shell)
	CarInterior.dress_lining(self, body, shell)   # --- carint seat --- a modelled cabin: the lining in its tones, not near-black
	for lname in ["head", "tail"]:
		if not parts.has(lname):
			continue
		var lamp := MeshInstance3D.new()
		lamp.name = "Lamps_" + lname
		lamp.mesh = parts[lname]
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.visible = false
		body.add_child(lamp)
		if lname == "head":
			_lamp_head = lamp
			lamp.material_override = _lamp_mat(Color(1.0, 0.93, 0.7), 1.5)
		else:
			_lamp_tail = lamp
	# furniture is laid out in vehicle space (metres, -Z forward) and rides on the leaning body
	var room := Node3D.new()
	room.name = "Cabin"
	model.add_child(room)
	room.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * mscale), Vector3.ZERO).affine_inverse()
	if CarInterior.has(vtype):
		return   # --- carint seat --- a modelled cabin takes the place of the box seats and dashboard below
	var seats: Array = SEAT_FIT.get(vtype, [])
	if seats.is_empty():
		return
	var s0 := Vector3(float(seats[0][0]), float(seats[0][1]), float(seats[0][2]))
	for sd in seats:
		var sp := Vector3(float(sd[0]), float(sd[1]), float(sd[2]))
		if absf(sp.y - s0.y) > 0.06:
			continue  # riders on an open load bed sit on the bed, not on a seat
		_cabin_box(room, Vector3(0.5, 0.14, 0.5), sp + Vector3(0, -0.07, 0.02), CABIN_SEAT)
		var back := _cabin_box(room, Vector3(0.5, 0.6, 0.12), sp + Vector3(0, 0.27, 0.34), CABIN_SEAT)
		back.rotation.x = 0.12
	# dashboard under the bottom edge of the windscreen (found from the forward-facing glass)
	var to_vehicle := Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * mscale), Vector3.ZERO) * _rel_xform(body, model)
	var gv: PackedVector3Array = parts.gv
	var gn: PackedVector3Array = parts.gn
	var lo := INF
	var wz := 0.0
	var ww := 0.0
	var found := false
	for i in gv.size():
		var n := (to_vehicle.basis * gn[i]).normalized()
		if n.z > -0.35:
			continue
		var v := to_vehicle * gv[i]
		if v.z > s0.z - 0.2:
			continue
		found = true
		if v.y < lo - 0.02:
			lo = v.y
			wz = v.z
			ww = absf(v.x)
		elif v.y < lo + 0.02:
			ww = maxf(ww, absf(v.x))
			wz = minf(wz, v.z)
	if not found:
		return
	var depth := clampf(absf(wz - s0.z) - 0.62, 0.12, 0.45)
	var dash_w := maxf(ww * 2.0, 0.7) + 0.06
	var zr := wz + depth - 0.02  # the face of the dash that looks at the driver
	_cabin_box(room, Vector3(dash_w, 0.26, depth), Vector3(0, lo - 0.13, zr - depth * 0.5), CABIN_DASH)
	# a low instrument hood with two dials in front of the driver (kept under the window line)
	_cabin_box(room, Vector3(0.3, 0.03, 0.1), Vector3(s0.x, lo + 0.012, zr - 0.02), CABIN_DARK)
	for dx in [-0.07, 0.07]:
		var dial := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.04
		cyl.bottom_radius = 0.04
		cyl.height = 0.012
		cyl.radial_segments = 14
		cyl.rings = 1
		dial.mesh = cyl
		dial.material_override = Toon.mat(Color(0.86, 0.84, 0.76), 0.0)
		dial.rotation.x = PI * 0.5
		dial.position = Vector3(s0.x + dx, lo - 0.055, zr + 0.004)
		dial.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		room.add_child(dial)


## A lamp that only glows (black base, so daylight adds nothing on top). Kept at a modest
## brightness on purpose: very bright saturated colours turn speckled under the paper-grain pass.
static func _lamp_mat(col: Color, strength: float) -> Material:
	var key := "%s|%.2f" % [col.to_html(), strength]
	if _lamp_mats.has(key):
		return _lamp_mats[key]
	var m: Material = Toon.mat(Color.BLACK, 0.0).duplicate()
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter("emission_color", col)
		(m as ShaderMaterial).set_shader_parameter("emission_strength", strength)
	elif m is StandardMaterial3D:
		(m as StandardMaterial3D).emission_enabled = true
		(m as StandardMaterial3D).emission = col
		(m as StandardMaterial3D).emission_energy_multiplier = strength
	_lamp_mats[key] = m
	return m


## Shows the lamp state on this screen (runs for every player, driver or not).
func _apply_lamps() -> void:
	if lamp_bits == _lamp_shown:
		return
	_lamp_shown = lamp_bits
	var braking := (lamp_bits & 1) != 0
	var lit := (lamp_bits & 2) != 0
	for l in headlights:
		(l as SpotLight3D).visible = lit
	# a tuning-garage repaint also swaps palette texels close to the factory hue, which can catch the
	# painted lamps (red cars: tail lamps, the yellow tractor: headlamps) - the lamp copies then stay
	# on, unlit, in their own colours
	var painted := not color.is_equal_approx(Color.WHITE) and color.a >= 0.5
	if _lamp_head:
		_lamp_head.visible = lit or painted
		_lamp_head.material_override = _lamp_mat(Color(1.0, 0.93, 0.7), 1.5) if lit else Toon.mat(LAMP_HEAD_OFF, 0.0)
	if _lamp_tail:
		_lamp_tail.visible = braking or lit or painted
		if braking:
			_lamp_tail.material_override = _lamp_mat(Color(1.0, 0.12, 0.07), 1.3)
		elif lit:
			_lamp_tail.material_override = _lamp_mat(Color(0.8, 0.07, 0.05), 0.6)
		else:
			_lamp_tail.material_override = Toon.mat(LAMP_TAIL_OFF, 0.0)
	# a soft red wash on the snow behind the car while braking in the dark
	if braking and lit and _lamp_tail:
		if _brake_glow == null:
			_brake_glow = OmniLight3D.new()
			_brake_glow.light_color = Color(1.0, 0.18, 0.12)
			_brake_glow.light_energy = 0.8
			_brake_glow.omni_range = 4.5
			_brake_glow.shadow_enabled = false
			_brake_glow.position = Vector3(0, 0.75, _length * 0.5 + 0.5)
			add_child(_brake_glow)
		_brake_glow.visible = true
	elif _brake_glow:
		_brake_glow.visible = false


func _cabin_box(parent: Node3D, size: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Toon.mat(col, 0.0)
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Repaint the car. "#ffffff" (or empty) keeps the factory paint.
func set_paint(c: Color) -> void:
	color = c
	var keep := c.is_equal_approx(Color.WHITE) or c.a < 0.5
	for mi in _paint_meshes:
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var mat := m.get_surface_override_material(s)
			if not (mat is ShaderMaterial):
				continue
			var dup := (mat as ShaderMaterial).duplicate() as ShaderMaterial
			if _paint_from.a > 0.0:
				dup.set_shader_parameter("paint_from", _paint_from)
				dup.set_shader_parameter("paint_to", c)
				dup.set_shader_parameter("paint_tol", 0.0 if keep else 0.13)
			else:
				var src := m.mesh.surface_get_material(s)
				if src and src.resource_name.to_lower() == "paint":
					var factory: Color = (src as BaseMaterial3D).albedo_color if src is BaseMaterial3D else Color.WHITE
					dup.set_shader_parameter("albedo", factory if keep else c)
			m.set_surface_override_material(s, dup)
	_lamp_shown = -1  # show the lamp copies again for the new paint


## Cartoon body language: the car body dips, leans and squashes on top of the real physics.
## Extra pull from standstill (on top of what the tyres can put down): m/s2 per unit of engine / weight.
const LAUNCH_PULL := 0.2


func _cartoon_body(delta: float) -> void:
	if model == null or delta <= 0.0:
		return
	var dt := minf(delta, 0.05)
	var v := net_velocity()
	var acc_w := (v - _vis_prev_v) / dt
	_vis_prev_v = v
	_vis_acc = _vis_acc.lerp(acc_w, 1.0 - exp(-10.0 * dt))
	var local := global_transform.basis.inverse() * _vis_acc
	var acc_fwd := -local.z
	var acc_right := local.x
	var target := Vector2(clampf(-acc_fwd * 0.008, -0.07, 0.07), clampf(-acc_right * 0.0055, -0.05, 0.05))
	_tilt_v += ((target - _tilt) * 90.0 - _tilt_v * 7.0) * dt
	_tilt += _tilt_v * dt
	# squash when landing / hitting bumps
	if local.y > 25.0:
		_sq_v -= clampf(local.y * 0.01, 0.0, 1.2)
	_sq_v += (-_sq * 140.0 - _sq_v * 8.0) * dt
	_sq = clampf(_sq + _sq_v * dt, -0.18, 0.18)
	model.rotation = Vector3(_tilt.x, PI, _tilt.y)
	model.scale = Vector3(mscale * (1.0 + _sq * 0.5), mscale * (1.0 - _sq), mscale * (1.0 + _sq * 0.5))
	_plant_wheels()


## The body leans and squashes for show; the wheels do not. Each wheel is put back where the
## suspension says it is, so the tyres stay on the road while the body dips and rolls above them
## (by calculation the full lean could push a front tyre up to ~14 cm into the road).
func _plant_wheels() -> void:
	if model == null or mscale <= 0.0:
		return
	var rest := Transform3D(Basis(Vector3.UP, PI) * Basis.from_scale(Vector3.ONE * mscale), Vector3.ZERO)
	var undo := model.transform.affine_inverse() * rest
	for w: Dictionary in wheels:
		var n: Node3D = w.node
		var rot: Vector3 = w.get("rot", Vector3.ZERO)
		n.transform = undo * Transform3D(Basis.from_euler(rot), Vector3(float(w.px), float(w.py), float(w.pz)))


func _tint_body(body_mesh: MeshInstance3D) -> void:
	# Kenney car bodies use a palette texture; multiply-tint toward the chosen paint color.
	for s in body_mesh.mesh.get_surface_count():
		var m := body_mesh.get_surface_override_material(s)
		if m is ShaderMaterial:
			var dup := (m as ShaderMaterial).duplicate() as ShaderMaterial
			var tint := Color(1, 1, 1).lerp(color, 0.0)
			dup.set_shader_parameter("albedo", tint)
			body_mesh.set_surface_override_material(s, dup)


static func _rel_xform(node: Node, top: Node) -> Transform3D:
	var t := Transform3D()
	var cur: Node = node
	while cur != null and cur != top:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


func half_width() -> float:
	return _half_w


func half_length() -> float:
	return _length * 0.5


func chase_extra() -> float:
	return clampf(_length - 4.0, 0.0, 3.0)


## Seat surfaces per vehicle type, vehicle space in metres (-Z = forward, driver on the left):
## [x, y, z] per seat. The sitter's hips rest here (HumanBody drops them onto it). Measured from
## the body meshes with `--shot seats --seat-profile`: head under the roof, legs in the footwell.
const SEAT_FIT := {
	"puddle": [[-0.42, 0.62, -0.15], [0.42, 0.62, -0.15]],
	"zephyr": [[-0.42, 0.6, -0.1], [0.42, 0.6, -0.1]],
	# --- carint seat --- the sedan's front seats stood under the windscreen: both rows moved back a little
	"comet": [[-0.45, 0.78, -0.05], [0.45, 0.78, -0.05], [-0.45, 0.78, 0.64], [0.45, 0.78, 0.64]],
	"bramble": [[-0.45, 0.8, -0.3], [0.45, 0.8, -0.3], [-0.45, 0.97, 0.95], [0.45, 0.97, 0.95]],
	"woolly": [[-0.45, 0.8, -0.3], [0.45, 0.8, -0.3], [-0.45, 0.8, 0.55], [0.45, 0.8, 0.55]],
	"snowdrift": [[-0.45, 0.8, -0.45], [0.45, 0.8, -0.45], [-0.45, 0.8, 0.35], [0.45, 0.8, 0.35], [-0.45, 0.8, 1.15], [0.45, 0.8, 1.15]],
	"hauler": [[-0.45, 0.85, -0.85], [0.45, 0.85, -0.85]],
	"flatbed": [[-0.45, 0.8, -1.15], [0.45, 0.8, -1.15]],
	"tumbleweed": [[0.0, 1.45, 0.58]],   # --- carint seat --- moved back from 0.3: room for the wheel and the dials
	"gizmo": [[0.0, 0.3, 0.15]],
	"frosty": [[0.0, 0.84, 0.5], [0.0, 0.86, 0.95]],   # --- carint seat --- both back on the seat: the driver sat over the handlebars, legs in the hood
	"sled": [[0.0, 0.37, 0.15]],
}


func seat_transform(i: int) -> Transform3D:
	_net_frame()
	var row := i / 2
	var side := -1.0 if i % 2 == 0 else 1.0
	var local := Vector3(side * _half_w * 0.42 * (0.0 if int(def.get("seats", 2)) == 1 else 1.0), wheel_radius * 0.55 + float(def.get("seat_y", 0.0)), -_length * 0.05 + row * _length * 0.28)
	var fit: Array = def.get("seat_fit", SEAT_FIT.get(vtype, []))
	if i >= 0 and i < fit.size():
		local = Vector3(float(fit[i][0]), float(fit[i][1]), float(fit[i][2]))
	var t := global_transform
	# ride along with the cartoon body lean / squash of the visual model
	if model and mscale > 0.0:
		var rest := Transform3D(Basis(Vector3.UP, PI) * Basis.from_scale(Vector3.ONE * mscale), Vector3.ZERO)
		var lean := model.transform * rest.affine_inverse()
		return Transform3D((t.basis * lean.basis).orthonormalized(), t * (lean * local))
	return Transform3D(t.basis.orthonormalized(), t * local)


func net_velocity() -> Vector3:
	return linear_velocity if not freeze else _net_v


func is_driver_local() -> bool:
	return Game.driver_of(String(name)) == Net.my_id() and Game.driver_of(String(name)) != 0


# ======================================================================== interaction
func get_prompt(p: Node) -> String:
	var items_line := ItemsBed.prompt(self, p as Player)   # --- items seat --- load a held thing, take one off the bed
	if items_line != "":
		return items_line
	var cap := Game._cargo_cap(String(name))
	if p.carrying == "xmas_tree":
		return "E: Load tree onto the %s (%d/%d)" % [def.name, Game.cargo_used(String(name)), cap]
	if String(p.carrying).begins_with("goods:"):
		if cap <= 0:
			return "The %s can't carry cargo" % def.name
		return "E: Load %s onto the %s (%d/%d)" % [Defs.carry_name(p.carrying), def.name, Game.cargo_used(String(name)), cap]
	var drv := Game.driver_of(String(name))
	if drv == 0:
		return "E: Drive the %s" % def.name
	return "E: Ride with %s" % Net.player_name(drv)


func interact(p: Node) -> void:
	if ItemsBed.interact(self, p as Player):   # --- items seat ---
		return
	if p.carrying == "xmas_tree" or String(p.carrying).begins_with("goods:"):
		Game.request("load_cargo", [String(name)])
	else:
		Game.request("enter_vehicle", [String(name)])


func driver_prompt() -> String:
	var t := ""
	if upside_t > 1.5:
		t = "R: Flip back"
	if fuel <= 0.01:
		t += "  OUT OF FUEL (find Snowcap Gas)"
	return t


# ======================================================================== authority
func on_seats_changed() -> void:
	_rest_end()    # somebody got in or out: a resting car is back at work at once
	_still_end()
	var drv := Game.driver_of(String(name))
	var new_auth := drv if drv != 0 else 1
	if get_multiplayer_authority() != new_auth:
		set_multiplayer_authority(new_auth)
		_snaps.clear()
		_net_reset()
	_update_freeze()
	if interior:
		interior.seats_changed()   # --- carint seat --- wakes the dials and the wheel, roof lamp at night


func _update_freeze() -> void:
	var mine := is_multiplayer_authority() or not Net.is_online()
	if mine:
		if freeze:
			freeze = false
			linear_velocity = _net_v
			sleeping = false
		if not resting:
			set_physics_process(true)
	else:
		_rest_end()   # only the PC that owns a car rests it; a copy just shows the news
		if not freeze:
			_net_v = linear_velocity
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = true
		# a copy is moved once per drawn picture (_net_frame), so it has nothing to do in the physics ticks
		set_physics_process(not NET_SMOOTH or _nc_old)


# ======================================================================== resting
# A car nobody drives that stands still stops working: no wheel rays, no forces, nothing per tick or per
# picture, and its body sleeps in the physics engine (a sleeping body stays exactly where it stands).
# It is back at work at once when somebody gets in or out, a test gives it pedals, or the engine wakes the
# body (a hit, a push); a slow watcher also looks 8 times a second whether it was moved by hand (tow,
# garage, reset) or whether the ground under a wheel changed, and tells the friends every few seconds
# where it stands (late joiners get it at once).
const REST_AFTER := 1.0      # seconds it must stand still first
const REST_SPEED := 0.03     # metres (and radians) per second: slower than this counts as standing
const REST_WATCH := 0.125    # resting: seconds between two looks (one wheel per look)
const REST_BEAT := 4.0       # resting: seconds between two "here I stand" messages
static var rest_off := false   # test flag --norest: cars never rest (for before / after runs)
static var rest_count := 0     # how many cars rest right now on this PC (for the measuring tools)
static var sent_n := 0         # car positions sent from this PC so far (for the measuring tools)
var resting := false
var _rest_t := 0.0
var _rest_need := REST_AFTER
var _rest_since := 0
var _rest_xf := Transform3D.IDENTITY
var _rest_timer: Timer
var _rest_i := 0
var _rest_beat := 0.0
var _rest_gnd: Array = []     # per look (4 wheels + straight down): [distance or -1, what it hit, where that thing stood]


func _rest_setup() -> void:
	_rest_timer = Timer.new()
	_rest_timer.wait_time = REST_WATCH
	_rest_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_rest_timer.timeout.connect(_rest_watch)
	add_child(_rest_timer)
	sleeping_state_changed.connect(_on_sleep_changed)
	if not Net.peer_ready.is_connected(_on_peer_ready):
		Net.peer_ready.connect(_on_peer_ready)


## Called every tick while the car is at work: counts how long a parked car has stood still.
func _rest_tick(delta: float) -> void:
	if not parked or rest_off or linear_velocity.length_squared() > REST_SPEED * REST_SPEED \
			or angular_velocity.length_squared() > REST_SPEED * REST_SPEED:
		_rest_t = 0.0
		return
	_rest_t += delta   # _physics_process starts the rest in the next tick


## One look at the ground: wheel i (0-3) along its spring, or 4 = straight down from the middle (for a car
## that lies on its roof or side). Returns [distance or -1, id of what was hit, where that thing stands].
func _rest_look(i: int) -> Array:
	var from: Vector3
	var to: Vector3
	if i < wheels.size():
		var w: Dictionary = wheels[i]
		from = global_transform * ((w.pos as Vector3) + Vector3(0, 0.35, 0))
		to = from - global_transform.basis.y * (0.35 + 0.13 + float(w.radius) + 0.25)
	else:
		from = global_transform * center_of_mass
		to = from + Vector3.DOWN * 2.2
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 4)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return [-1.0, 0, Transform3D.IDENTITY]
	var col := hit.collider as Node3D
	return [from.distance_to(hit.position), int(hit.collider_id), col.global_transform if col else Transform3D.IDENTITY]


func _rest_begin() -> void:
	_rest_t = 0.0
	if rest_off or not test_input.is_empty() or Game.driver_of(String(name)) != 0 \
			or linear_velocity.length_squared() > REST_SPEED * REST_SPEED or angular_velocity.length_squared() > REST_SPEED * REST_SPEED:
		return   # somebody got in or something hit it since the last tick
	var looks: Array = []
	for i in wheels.size() + 1:
		var g := _rest_look(i)
		var on: Object = instance_from_id(int(g[1])) if int(g[1]) != 0 else null
		if on is RigidBody3D or on is CharacterBody3D:
			return   # it stands on something that moves by itself (another car): stay at work
		looks.append(g)
	_rest_gnd = looks
	_rest_i = 0
	resting = true
	rest_count += 1
	_rest_since = Time.get_ticks_msec()
	if global_transform.basis.y.dot(Vector3.UP) < 0.3:
		upside_t = maxf(upside_t, 2.0)   # on its roof: the "flip back" offer must not wait for it to wake
	# everything that would settle by itself is put to its end value, so nothing is left half-way
	drift_amount = 0.0
	_rpm = 0.0
	is_burnout = false
	for p in smoke:
		(p as CPUParticles3D).emitting = false
	_model_at_rest()
	_apply_lamps()
	if _engine and _engine.playing:
		_engine.stop()
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_send_now()
	sleeping = true
	_rest_xf = global_transform
	set_physics_process(false)
	set_process(_nc_probe)
	_rest_beat = randf_range(REST_BEAT * 0.5, REST_BEAT)
	_rest_timer.start(REST_WATCH * randf_range(0.5, 1.5))   # first look a little early or late: the cars do not all look in the same tick


func _rest_end() -> void:
	if not resting:
		return
	resting = false
	rest_count -= 1
	# a rest that ended almost at once (something keeps nudging it) makes the next one wait longer
	_rest_need = minf(_rest_need * 2.0, 8.0) if Time.get_ticks_msec() - _rest_since < 600 else REST_AFTER
	_rest_t = 0.0
	_rest_timer.stop()
	set_physics_process(true)
	set_process(true)
	if sleeping:
		sleeping = false
	_send_t = SEND_SLOW   # the friends hear about it in the very next tick


func _on_sleep_changed() -> void:
	if resting and not sleeping:
		_rest_end()   # the physics engine woke the body: something hit or pushed it


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and resting:
		_rest_end()   # put somewhere else by hand (tow, garage, reset, a test): back at work at once


## 8 times a second while resting: was it moved by hand, did the engine wake it, is the ground still there?
func _rest_watch() -> void:
	if not resting:
		_rest_timer.stop()
		return
	if not sleeping or not global_transform.is_equal_approx(_rest_xf) or not is_multiplayer_authority() and Net.is_online():
		_rest_end()
		return
	_rest_timer.wait_time = REST_WATCH
	var was: Array = _rest_gnd[_rest_i]
	var now := _rest_look(_rest_i)
	_rest_i = (_rest_i + 1) % _rest_gnd.size()
	if int(now[1]) != int(was[1]) or absf(float(now[0]) - float(was[0])) > 0.02 or not (now[2] as Transform3D).is_equal_approx(was[2]):
		_rest_end()
		return
	_rest_beat -= REST_WATCH
	if _rest_beat <= 0.0:
		_rest_beat = REST_BEAT
		_send_now()


## A friend's world is ready (joined late): every resting car tells where it stands within a blink.
func _on_peer_ready(_id: int) -> void:
	if resting:
		_rest_beat = minf(_rest_beat, randf_range(0.2, 0.6))


## The body-language springs (lean, squash) put straight, as they are after standing a while.
func _model_at_rest() -> void:
	_tilt = Vector2.ZERO
	_tilt_v = Vector2.ZERO
	_sq = 0.0
	_sq_v = 0.0
	_vis_acc = Vector3.ZERO
	_vis_prev_v = Vector3.ZERO
	if model:
		model.rotation = Vector3(0, PI, 0)
		model.scale = Vector3.ONE * mscale
		_plant_wheels()


## Where cargo rides on each body (vehicle space, metres; +Z = rear): floor centre, usable
## width/length, crates per layer (cols x rows). rack = roof rack drawn under the load,
## deck = wooden carry platform drawn under it, inside = hidden in a closed van box.
const CARGO_BEDS := {
	"truck": {"pos": Vector3(0, 0.97, 1.2), "size": Vector2(1.5, 1.55), "cols": 3, "rows": 3},
	"delivery-flat": {"pos": Vector3(0, 0.81, 0.95), "size": Vector2(1.8, 3.05), "cols": 3, "rows": 6},
	"delivery": {"pos": Vector3(0, 0.9, 1.0), "size": Vector2(1.6, 3.0), "cols": 3, "rows": 6, "inside": true},
	"van": {"pos": Vector3(0, 0.9, 0.9), "size": Vector2(1.6, 1.4), "cols": 3, "rows": 3, "inside": true},
	"sedan": {"pos": Vector3(0, 2.16, 0.3), "size": Vector2(1.0, 0.95), "cols": 2, "rows": 2, "rack": true},
	"sedan-sports": {"pos": Vector3(0, 1.84, 0.3), "size": Vector2(0.95, 0.95), "cols": 2, "rows": 2, "rack": true},
	"hatchback-sports": {"pos": Vector3(0, 1.84, 0.5), "size": Vector2(0.95, 1.45), "cols": 2, "rows": 3, "rack": true},
	"suv": {"pos": Vector3(0, 2.16, 0.5), "size": Vector2(1.0, 1.65), "cols": 2, "rows": 3, "rack": true},
	"tractor": {"pos": Vector3(0, 1.1, 1.95), "size": Vector2(1.3, 0.85), "cols": 3, "rows": 2, "deck": true},
	"kart-oobi": {"pos": Vector3(0, 0.86, 0.72), "size": Vector2(0.95, 0.42), "cols": 2, "rows": 1, "deck": true},
	"snowmobile": {"pos": Vector3(0, 0.9, 1.08), "size": Vector2(0.95, 0.42), "cols": 2, "rows": 1, "deck": true},
	"sled": {"pos": Vector3(0, 0.43, 0.85), "size": Vector2(0.95, 0.42), "cols": 2, "rows": 1},
}
const CRATE_H := 0.34
var _cargo_count := 0
const TREE_H := 0.5


func cargo_bed() -> Dictionary:
	if def.has("cargo_bed"):
		return def.cargo_bed
	var stem := String(def.get("model", "")).get_file().get_basename()
	return CARGO_BEDS.get(stem, {"pos": Vector3(0, 1.0, 0.5), "size": Vector2(1.0, 1.0), "cols": 2, "rows": 2, "rack": true})


## Crates stack neatly in layers on the bed (or roof rack); Christmas trees ride on top, lengthwise.
func set_cargo_visual(n: int, crates: Array = []) -> void:
	for c in cargo_root.get_children():
		c.queue_free()
	var total := n + crates.size()
	_cargo_count = total
	_show_kit("roof_rack_presents", total == 0)
	var bed := cargo_bed()
	if total == 0 or bool(bed.get("inside", false)):
		return
	var floor_p: Vector3 = bed.pos
	var size: Vector2 = bed.size
	var cols := int(bed.cols)
	var rows := int(bed.rows)
	if bool(bed.get("rack", false)) or bool(bed.get("deck", false)):
		var deck := bool(bed.get("deck", false))
		var th := 0.08 if deck else 0.05
		Props.box(Vector3(size.x + 0.08, th, size.y + 0.08), Color("#8a5c35") if deck else Color(0.16, 0.16, 0.19), floor_p - Vector3(0, th * 0.5, 0), cargo_root, 0.0)
		if not deck:
			for sx in [-1.0, 1.0]:
				Props.box(Vector3(0.05, 0.07, size.y + 0.1), Color(0.16, 0.16, 0.19), floor_p + Vector3(sx * (size.x * 0.5 + 0.02), 0.035, 0), cargo_root, 0.0)
	var per_layer := cols * rows
	for i in crates.size():
		var cr := Props.carry_item(String(crates[i]))
		cargo_root.add_child(cr)
		var layer := i / per_layer
		var k := i % per_layer
		var cx := (float(k % cols) - (cols - 1) * 0.5) * (size.x / cols)
		var cz := (float(k / cols) - (rows - 1) * 0.5) * (size.y / rows)
		cr.position = Vector3(floor_p.x + cx, floor_p.y + 0.16 + layer * CRATE_H, floor_p.z + cz)
		cr.rotation.y = (float((i * 7) % 5) - 2.0) * 0.04  # hand-stacked, not machine-perfect
	# trees ride on top of the crates, lengthwise (the cut tree model lies along X: 1.26 m x 0.45 m)
	var tree_y := floor_p.y + ceilf(float(crates.size()) / per_layer) * CRATE_H
	var per_tree_row := maxi(1, int((size.x + 0.15) / 0.5))
	for i in n:
		var t := Props.carry_item("xmas_tree")
		cargo_root.add_child(t)
		var layer := i / per_tree_row
		var k := i % per_tree_row
		var in_row := mini(per_tree_row, n - layer * per_tree_row)
		t.rotation = Vector3(0, PI * 0.5 + (0.05 if i % 2 == 0 else -0.05), 0)
		t.scale = Vector3.ONE * 1.2
		t.position = Vector3(floor_p.x + (float(k) - (in_row - 1) * 0.5) * 0.5, tree_y + 0.26 + layer * TREE_H, floor_p.z)


func _show_kit(prefix: String, on: bool) -> void:
	if _kits == null or not is_instance_valid(_kits):
		return
	for k in _kits.get_children():
		if String(k.name).begins_with(prefix):
			(k as Node3D).visible = on


# ======================================================================== physics
func _physics_process(delta: float) -> void:
	var mine := is_multiplayer_authority() or not Net.is_online()
	if not mine:
		if NET_SMOOTH and not _nc_old:
			return   # shown once per drawn frame instead, see _net_frame()
		_remote_update()
		_animate_wheels(delta, true)
		return
	if _rest_t >= _rest_need:
		# stood still long enough: rest now, BEFORE this tick's forces are handed to the engine (a force
		# given to a body that then sleeps would wait there and kick it when it wakes)
		_rest_begin()
	if resting:
		set_physics_process(false)   # (stays off while it rests, also when a measuring tool switched it on)
		return
	_read_input(delta)
	_simulate(delta)
	_animate_wheels(delta, false)
	_send_state(delta)
	_rest_tick(delta)


func _read_input(delta: float) -> void:
	var drv := Game.driver_of(String(name))
	var t := 0.0
	var b := 0.0
	var s := 0.0
	var hb := false
	if drv != 0 and drv == Net.my_id():
		var p := get_tree().get_first_node_in_group("local_player")
		if p and p.is_bot and p.bot:
			t = p.bot.car_throttle
			b = p.bot.car_brake
			s = p.bot.car_steer
			hb = handbrake
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			t = Input.get_action_strength("accelerate")
			b = Input.get_action_strength("brake")
			s = Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
			hb = Input.is_action_pressed("handbrake")
			if Input.is_action_just_pressed("flip_car") and upside_t > 1.5:
				_flip_back()
			if Input.is_action_just_pressed("headlights"):
				lights_on = not lights_on
			if Input.is_action_pressed("horn"):
				_horn_t = 0.15
	if not test_input.is_empty():
		t = float(test_input.get("t", 0.0))
		b = float(test_input.get("b", 0.0))
		s = float(test_input.get("s", 0.0))
		hb = bool(test_input.get("hb", false))
	if fuel <= 0.0 and vtype != "sled":
		t = 0.0
	throttle = move_toward(throttle, t, delta * 6.0)
	brake = b
	handbrake = hb
	var speed := linear_velocity.length()
	# speed-sensitive steering: full lock for parking, calmer at speed (keyboard steering is all-or-nothing)
	var max_steer: float = float(def.get("steer", 0.55)) * clampf(1.0 / (1.0 + speed * 0.06), 0.16, 1.0)
	# counter-steer assist while drifting and not steering
	var target := s * max_steer
	if absf(s) < 0.1 and drift_amount > 0.15 and speed > 4.0:
		var local_v := global_transform.basis.inverse() * linear_velocity
		var slip := atan2(local_v.x, -local_v.z)
		target = clampf(-slip * 0.6, -max_steer, max_steer)
	steer = move_toward(steer, target, delta * 3.2)
	parked = drv == 0 and test_input.is_empty()
	_pedal_b = b
	var fwd_v := -(global_transform.basis.inverse() * linear_velocity).z
	if b <= 0.05:
		_stop_pause = 0.0
	elif fwd_v >= 1.0:
		_stop_pause = STOP_PAUSE
	if parked:
		throttle = 0.0
		brake = 0.0
		handbrake = false
		_hold = true
		_hold_t = 0.0
	elif _stop_pause > 0.0 and t <= 0.05 and fwd_v < 1.0 and fwd_v > -0.5:
		# braked to a stop: stand first (let go now and the car stays put, also on a hill);
		# keep the key down a moment longer and it backs up
		_stop_pause -= delta
		_hold = true
		brake = 0.0
	elif t > 0.05 or b > 0.05:
		_hold = false
		_hold_t = 0.0
	elif hb and speed < 1.5:
		_hold = true  # handbrake at a standstill = parked on the spot until the next pedal
	elif speed < 0.6:
		# stopped with both pedals up: after a moment the car holds itself (waiting for friends on a hill)
		_hold_t += delta
		if _hold_t > 0.7:
			_hold = true
	else:
		_hold_t = 0.0


func _simulate(delta: float) -> void:
	var state := get_world_3d().direct_space_state
	var b := global_transform.basis
	var up := b.y
	var fwd := -b.z
	var com_world := global_transform * center_of_mass
	var g := 9.8
	var wheel_mass := mass / 4.0
	var static_comp := 0.13
	var travel := 0.35
	var k := wheel_mass * g / static_comp
	var c := 2.0 * 0.38 * sqrt(k * wheel_mass)
	var local_v := b.inverse() * linear_velocity
	var fwd_speed := -local_v.z
	var speed := linear_velocity.length()
	var top: float = minf(float(def.top_speed), 110.0)
	var grounded_count := 0
	var was_burn := is_burnout
	is_burnout = throttle > 0.5 and brake > 0.5 and absf(fwd_speed) < 4.0
	# burnout mechanics: hold W+S to spin the tires; let go of S after 1 s+ to LAUNCH forward,
	# and a long burnout (2 s+) scores points like a drift
	if is_burnout:
		_burn_t += delta
		_spray_t -= delta
		if _spray_t <= 0.0:
			_spray_t = 0.12
			_burnout_spray()
	elif was_burn:
		var mine_drv := Game.driver_of(String(name)) == Net.my_id()
		if _burn_t >= 1.0 and throttle > 0.5:
			apply_central_impulse(-b.z * mass * clampf(_burn_t, 1.0, 3.0) * 1.8)
		if _burn_t >= 2.0 and vtype != "sled" and mine_drv:
			var bpts := int(minf(_burn_t, 10.0) * 150.0)
			Game.request("drift_score", [bpts])
			Events.toast.emit("Burnout! %.1f s  (%d points)" % [_burn_t, bpts])
		_burn_t = 0.0
	var driven := []
	match str(def.get("drive", "rwd")):
		"fwd": driven = [0, 1]
		"awd": driven = [0, 1, 2, 3]
		_: driven = [2, 3]
	var engine_f := 0.0
	if throttle > 0.0 and not is_burnout:
		var ratio := clampf(fwd_speed / top, 0.0, 1.0)
		engine_f = float(def.engine) * 1.3 * throttle * (1.0 - ratio * ratio)
	var reverse_f := 0.0
	var brake_f := 0.0
	if brake > 0.0 and not is_burnout:
		if fwd_speed > 1.0:
			brake_f = mass * 9.0 * brake
		else:
			reverse_f = -float(def.engine) * 0.45 * brake * (1.0 if fwd_speed > -9.0 else 0.0)
	var drift_sum := 0.0
	var rolls := [0.0, 0.0, 0.0, 0.0]
	# standing still means standing still: a held vehicle remembers its spot and its tyres pull it back
	# there (within their grip), so it does not creep down a hill. Shoved or towed away = new spot.
	var hold_pull := Vector3.ZERO
	if (parked or _hold) and speed < 1.0:
		if _hold_at == Vector3.INF or global_position.distance_to(_hold_at) > 0.6:
			_hold_at = global_position
		hold_pull = (_hold_at - global_position) * HOLD_SPRING
	else:
		_hold_at = Vector3.INF
	for i in wheels.size():
		var w: Dictionary = wheels[i]
		var mount: Vector3 = global_transform * (w.pos + Vector3(0, travel, 0))
		var ray_len: float = travel + static_comp + w.radius + 0.25
		var q := PhysicsRayQueryParameters3D.create(mount, mount - up * ray_len, 1 | 4)
		q.exclude = [get_rid()]
		var hit := state.intersect_ray(q)
		if hit.is_empty():
			w.grounded = false
			w.last_len = -1.0
			w.comp = lerpf(w.comp, 0.0, 0.2)
			continue
		grounded_count += 1
		w.grounded = true
		var dist: float = mount.distance_to(hit.position)
		var spring_len := dist - float(w.radius)
		var rest := travel + static_comp
		var comp := rest - spring_len
		w.comp = spring_len
		var dlen := 0.0 if w.last_len < 0.0 else (spring_len - float(w.last_len)) / delta
		w.last_len = spring_len
		var load := maxf(0.0, k * comp - c * dlen)
		load = minf(load, wheel_mass * g * 6.0)
		rolls[i] = comp
		var contact: Vector3 = hit.position
		apply_force(up * load, contact - global_position)
		# surface
		var surf := "default"
		var col: Object = hit.collider
		if col and col.has_meta("surface"):
			surf = str(col.get_meta("surface"))
		w.surface = surf
		var mu: float = SURFACE_GRIP.get(surf, 0.8) * float(def.get("surf", {}).get(surf, 1.0))
		# tire frame
		var steer_a: float = steer if w.front else 0.0
		var wb := b.rotated(up, steer_a)
		var w_fwd := -wb.z
		var w_right := wb.x
		var pv := linear_velocity + angular_velocity.cross(contact - com_world)
		var lat_v := pv.dot(w_right)
		var lon_v := pv.dot(w_fwd)
		# grip model
		var grip: float = float(def.grip) if w.front else float(def.rear_grip)
		var slip_ang := atan2(absf(lat_v), absf(lon_v) + 0.5)
		if not w.front:
			# the tail lets go as it slides... but bites again at walking pace so you can always drive off
			grip *= 1.0 - float(def.drift) * smoothstep(0.12, 0.5, slip_ang) * smoothstep(1.5, 6.0, speed)
			if handbrake:
				grip *= 0.32
			if is_burnout:
				grip *= 0.35
		var max_f := mu * grip * maxf(load, wheel_mass * g * 0.25) * 1.25
		var lat_f := -lat_v * wheel_mass * 9.0
		var lon_f := 0.0
		if i in driven:
			lon_f += (engine_f + reverse_f) / float(driven.size())
		if brake_f > 0.0:
			lon_f -= signf(lon_v) * brake_f / 4.0
		if handbrake and not w.front:
			lon_f -= signf(lon_v) * mass * 4.0 / 2.0
		if parked or _hold:
			lon_f = (hold_pull.dot(w_fwd) - lon_v * 8.0) * wheel_mass  # parking brake: hold still, never drive
			lat_f += hold_pull.dot(w_right) * wheel_mass
		lon_f -= clampf(lon_v, -14.0, 14.0) * wheel_mass * float(def.get("roll", 0.12))  # rolling resistance (levels off above 50 km/h)
		if TC_FLOOR < 1.0 and not is_burnout and not handbrake and not parked:
			# traction control: a tyre keeps its sideways grip first and the engine/brakes get what's
			# left (but never less than ~half), so full throttle in a bend slides instead of spinning out
			var lat_c := clampf(lat_f, -max_f, max_f)
			var room := maxf(sqrt(maxf(max_f * max_f - lat_c * lat_c, 0.0)), max_f * TC_FLOOR)
			lon_f = clampf(lon_f, -room, room)
		var total := Vector2(lat_f, lon_f)
		var slipping := false
		if total.length() > max_f:
			total = total.normalized() * max_f
			slipping = true
		w.slip = clampf(absf(lat_v) / 6.0, 0.0, 1.0) if slipping or handbrake else 0.0
		if not w.front:
			drift_sum += w.slip
		# apply lateral force between contact and COM height to control body roll (anti-roll)
		var ar: float = def.anti_roll
		var app := contact.lerp(com_world, ar) - global_position
		apply_force(w_right * total.x, app)
		apply_force(w_fwd * total.y, contact.lerp(com_world, 0.5) - global_position)
	# roll stabilizer: arcade cars stay planted, tippy minis much less so
	if grounded_count >= 2:
		var roll := b.x.dot(Vector3.UP)
		var stab := (8.0 if def.get("tippy", false) else 32.0) * float(def.get("stab_mult", 1.0))
		apply_torque(fwd * roll * mass * stab - fwd * angular_velocity.dot(fwd) * mass * 1.5)
	# anti-roll bars
	for pair in [[0, 1], [2, 3]]:
		var a: Dictionary = wheels[pair[0]]
		var bb: Dictionary = wheels[pair[1]]
		if a.grounded and bb.grounded:
			var diff: float = (float(rolls[pair[0]]) - float(rolls[pair[1]])) * k * float(def.anti_roll) * 0.8
			apply_force(-up * diff, (global_transform * (a.pos as Vector3)) - global_position)
			apply_force(up * diff, (global_transform * (bb.pos as Vector3)) - global_position)
	_drift_catch(grounded_count, local_v, up)
	drift_amount = lerpf(drift_amount, drift_sum * 0.5 + (0.6 if is_burnout else 0.0), 0.15)
	# air drag
	apply_central_force(-linear_velocity * speed * 0.35)
	if grounded_count >= 3 and not parked and not _hold and b.y.dot(Vector3.UP) > 0.7:
		# a firm shove off the line and through the middle of the range: stronger for a strong engine in a
		# light car (so engine upgrades and tuning add to it), fading out as the top speed comes near
		if throttle > 0.0 and not is_burnout and not handbrake and vtype != "sled" and fwd_speed > -1.0:
			var launch_a := clampf(float(def.engine) / maxf(mass, 1.0) * LAUNCH_PULL, 2.0, 7.0)
			var launch_r := clampf(fwd_speed / top, 0.0, 1.0)
			apply_central_force(-b.z * mass * launch_a * throttle * (1.0 - launch_r * launch_r))
		# brakes bite harder the faster you go, so stopping from the new top speeds stays short
		if brake > 0.0 and not is_burnout and fwd_speed > 20.0 and speed > 1.0:
			apply_central_force(-linear_velocity / speed * mass * brake * clampf((fwd_speed - 20.0) * 0.3, 0.0, 9.0))
	# burnout: spin in place with steering
	if is_burnout:
		apply_torque(up * steer * mass * 3.0)
	# yaw damping when drifting (keeps it controllable, counter-steer assist)
	if grounded_count >= 3 and absf(steer) < 0.05:
		var yaw_rate := angular_velocity.dot(up)
		apply_torque(-up * yaw_rate * mass * 0.6)
	# in-air (really airborne, not lying on its side): gently level out
	if grounded_count == 0:
		var q2 := PhysicsRayQueryParameters3D.create(com_world, com_world + Vector3.DOWN * 2.2, 1)
		q2.exclude = [get_rid()]
		if state.intersect_ray(q2).is_empty():
			var axis := up.cross(Vector3.UP)
			apply_torque(axis * mass * 6.0 - angular_velocity * mass * 0.4)
	# upside-down detection
	if up.dot(Vector3.UP) < 0.3 and speed < 4.0:
		upside_t += delta
	else:
		upside_t = 0.0
	# drift scoring for the local driver: angle x speed x time, banked after 1.2 s of grip
	if Game.driver_of(String(name)) == Net.my_id() and grounded_count >= 3:
		var slip_deg := rad_to_deg(absf(atan2(local_v.x, maxf(absf(local_v.z), 0.1))))
		if slip_deg > 14.0 and speed > 6.0:
			drift_score += slip_deg * speed * delta * 0.5
			_drift_idle = 0.0
		elif drift_score > 0.0:
			_drift_idle += delta
			if _drift_idle > 1.2:
				drift_score = minf(drift_score, 6000.0)
				if drift_score >= 150.0 and vtype != "sled":
					Game.request("drift_score", [int(drift_score)])
					Events.toast.emit("Drift! %d points" % int(drift_score))
				drift_score = 0.0
				_drift_idle = 0.0
	# fuel
	if vtype != "sled":  # a wooden sled burns nothing (and never runs dry)
		fuel = maxf(0.0, fuel - throttle * delta * 0.00055)
	_fuel_report_t += delta
	if _fuel_report_t > 5.0 and Game.driver_of(String(name)) == Net.my_id():
		_fuel_report_t = 0.0
		Game.request("fuel_report", [String(name), fuel])
	# effects
	var smoking := (drift_amount > 0.35 and speed > 5.0) or is_burnout
	for p in smoke:
		(p as CPUParticles3D).emitting = smoking
	var has_driver := Game.driver_of(String(name)) != 0 or not test_input.is_empty()
	var braking := handbrake or (brake > 0.1 and fwd_speed > 0.3 and not is_burnout) or (throttle > 0.1 and fwd_speed < -0.6) or (_pedal_b > 0.1 and _hold)
	var lit := lights_on or (Game.is_night() and has_driver)
	lamp_bits = (1 if braking and has_driver else 0) | (2 if lit else 0) | (4 if is_burnout else 0)
	_rpm = lerpf(_rpm, clampf(absf(fwd_speed) / top, 0.0, 1.0) * 0.7 + throttle * 0.35 + (0.5 if is_burnout else 0.0), 0.1)


## The tail may swing out (slidy!), but past ~35 degrees (~60 with the handbrake) the yaw is
## damped so a slide never turns into a helpless spin-out that leaves you stuck sideways.
func _drift_catch(grounded_count: int, local_v: Vector3, up: Vector3) -> void:
	var fwd_speed := -local_v.z
	if grounded_count < 3 or fwd_speed < 2.0 or is_burnout:
		return
	var beta := atan2(local_v.x, fwd_speed)
	var yaw_rate := angular_velocity.dot(up)
	var lim := 1.0 if handbrake else 0.5
	var over := clampf((absf(beta) - lim) / 0.4, 0.0, 1.0)
	if over > 0.0 and beta * yaw_rate > 0.0:
		apply_torque(-up * yaw_rate * mass * DRIFT_CATCH * over)


## Snow (or tire smoke) kicked up by the spinning rear wheels.
func _burnout_spray() -> void:
	var w := get_tree().get_first_node_in_group("world")
	if w == null or not w.has_method("spawn_puff"):
		return
	for wh in wheels:
		if bool(wh.front) or not bool(wh.grounded):
			continue
		var wp: Vector3 = global_transform * (wh.pos as Vector3)
		var on_road := str(wh.surface) in ["asphalt", "dirt"]
		w.spawn_puff(wp + global_transform.basis.z * 0.4, Color(0.62, 0.62, 0.64) if on_road else Color(0.96, 0.97, 1.0), 0.55)


## Tracks in the snow / rubber on the road under every wheel (local and remote cars).
func _emit_tracks(delta: float) -> void:
	if TireTracks.inst == null or wheels.is_empty() or model == null:
		return
	if _trk_last.size() != wheels.size():
		_trk_last.resize(wheels.size())
		_trk_last.fill(Vector3.INF)
	var mine := is_multiplayer_authority() or not Net.is_online()
	var v := linear_velocity if mine else net_velocity()
	if v.length() < 0.8 and not is_burnout:
		return
	_trk_t -= delta
	if not mine:
		var gy := MapBuilder.height(global_position.x, global_position.z)
		if global_position.y - gy > 2.4:
			_trk_last.fill(Vector3.INF)
			return
	var width := 0.12 if vtype == "sled" else 0.0
	for i in wheels.size():
		var w: Dictionary = wheels[i]
		if mine and not bool(w.grounded):
			_trk_last[i] = Vector3.INF
			continue
		var wp: Vector3 = global_transform * (w.pos as Vector3)
		var last: Vector3 = _trk_last[i]
		if last == Vector3.INF:
			_trk_last[i] = wp
			continue
		var burn := is_burnout and not bool(w.front)
		var flat := Vector2(wp.x - last.x, wp.z - last.z)
		if flat.length() < 0.5 and not (burn and _trk_t <= 0.0):
			continue
		var kind := TireTracks.kind_at(wp)
		if mine:
			match str(w.surface):
				"asphalt":
					kind = TireTracks.Kind.RUBBER
				"dirt":
					kind = TireTracks.Kind.DIRT
				"ice":
					kind = TireTracks.Kind.ICE
				"snow":
					kind = TireTracks.Kind.SNOW
		var skid := burn or (mine and float(w.slip) > 0.35)
		if (kind == TireTracks.Kind.RUBBER or kind == TireTracks.Kind.DIRT) and not skid:
			_trk_last[i] = wp
			continue
		var dir := Vector3(flat.x, 0, flat.y) if flat.length() > 0.05 else -global_transform.basis.z
		var tw := width if width > 0.0 else maxf(0.22, float(w.radius) * 0.75)
		TireTracks.inst.mark(Vector3(wp.x, MapBuilder.height(wp.x, wp.z), wp.z), dir, tw, kind, maxf(0.55, flat.length() * 1.1))
		_trk_last[i] = wp
	if _trk_t <= 0.0:
		_trk_t = 0.08


## Garage upgrades change the handling numbers (and show off some parts).
func apply_upgrades(up: Dictionary) -> void:
	upgrades = up.duplicate()
	var d: Dictionary = (Defs.VEHICLES[vtype] as Dictionary).duplicate(true)
	var e := clampi(int(up.get("engine", 0)), 0, 2)
	d.engine = float(d.engine) * [1.0, 1.18, 1.38][e]
	d.top_speed = float(d.top_speed) * [1.0, 1.07, 1.15][e]
	var t := clampi(int(up.get("tires", 0)), 0, 2)
	d.grip = float(d.grip) * [1.0, 1.08, 1.15][t]
	d.rear_grip = float(d.rear_grip) * [1.0, 1.08, 1.15][t]
	var surf: Dictionary = (d.get("surf", {}) as Dictionary).duplicate()
	surf["snow"] = float(surf.get("snow", 1.0)) * [1.0, 1.2, 1.4][t]
	surf["ice"] = float(surf.get("ice", 1.0)) * [1.0, 1.25, 1.8][t]
	d["surf"] = surf
	d["stab_mult"] = [1.0, 1.5, 2.1][clampi(int(up.get("suspension", 0)), 0, 2)]
	def = d
	if HaulExt.ON:   # --- haul seat --- Grandpa's tired engine, less top speed with a trailer on
		HaulExt.tune(self)
	_apply_kit_visuals()


func _apply_kit_visuals() -> void:
	if _kits and is_instance_valid(_kits):
		_kits.queue_free()
	_kits = VehicleKits.dress(self, upgrades) if model else null
	_show_kit("roof_rack_presents", _cargo_count == 0)


func _flip_back() -> void:
	_rest_end()
	var yaw := atan2(-global_transform.basis.z.x, -global_transform.basis.z.z)
	global_transform = Transform3D(Basis(Vector3.UP, yaw + PI), global_position + Vector3(0, 1.6, 0))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	upside_t = 0.0


func _animate_wheels(delta: float, remote: bool) -> void:
	var speed := -(global_transform.basis.inverse() * net_velocity()).z
	for i in wheels.size():
		var w: Dictionary = wheels[i]
		w.spin = fmod(float(w.spin) + speed / float(w.radius) * delta, TAU)
		var spin_rate := float(w.spin)
		if is_burnout and not w.front:
			spin_rate = fmod(Time.get_ticks_msec() / 40.0, TAU)
		var steer_a: float = steer if w.front else 0.0
		w.rot = Vector3(-spin_rate, steer_a, 0)
		if not remote and w.grounded:
			w.py = lerpf(float(w.py), float(w.rest_y) + clampf((0.35 - float(w.comp)) / mscale, -0.12, 0.15), 0.4)
		elif not remote:
			w.py = lerpf(float(w.py), float(w.rest_y) - 0.1, 0.2)


# ======================================================================== audio
var _horn: AudioStreamPlayer3D


func _setup_audio() -> void:
	_engine = AudioStreamPlayer3D.new()
	_engine.bus = "SFX"
	if ResourceLoader.exists("res://assets/audio/sfx/engine_loop_mid.wav") and vtype != "sled":
		_engine.stream = load("res://assets/audio/sfx/engine_loop_mid.wav")
	_engine.unit_size = 7.0
	_engine.max_distance = 70.0
	_engine.volume_db = -10.0
	add_child(_engine)
	_horn = AudioStreamPlayer3D.new()
	_horn.bus = "SFX"
	if ResourceLoader.exists("res://assets/audio/sfx/car_horn.wav"):
		_horn.stream = load("res://assets/audio/sfx/car_horn.wav")
	_horn.unit_size = 10.0
	_horn.max_distance = 120.0
	_horn.volume_db = -8.0   # was the loudest sound in the game
	add_child(_horn)


func _process(_delta: float) -> void:
	_net_frame()
	_cartoon_body(_delta)
	_emit_tracks(_delta)
	_apply_lamps()
	if _nc_probe:
		_probe_frame(_delta)
	if _engine == null or _engine.stream == null:
		return
	var occupied := Game.driver_of(String(name)) != 0
	if not occupied:
		if _engine.playing:
			_engine.stop()
		return
	if not _engine.playing:
		_engine.play()
	var kind := 1.0
	if vtype == "gizmo":
		kind = 1.25
	elif vtype in ["tumbleweed", "flatbed", "hauler"]:
		kind = 0.8
	kind = float(def.get("engine_pitch", kind))
	_engine.pitch_scale = clampf(0.65 + _rpm * 1.15, 0.5, 2.2) * kind
	_engine.volume_db = lerpf(-17.0, -10.0, clampf(_rpm, 0.0, 1.0))   # was -14..-6: louder than the music at full throttle
	if _horn_t > 0.0:
		_horn_t = 0.0
		if not _horn.playing:
			_horn.play()
			for id in Net.targets():
				_rpc_horn.rpc_id(id)


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_horn() -> void:
	if multiplayer.get_remote_sender_id() == get_multiplayer_authority() and _horn and not _horn.playing:
		_horn.play()


# ======================================================================== network
func _send_state(delta: float) -> void:
	if not Net.is_online():
		return
	_send_t += delta
	var rate := SEND_FAST if (linear_velocity.length() > 0.2 or angular_velocity.length() > 0.2) else SEND_SLOW
	if _send_t < rate:
		return
	_send_t = 0.0
	_send_now()


func _send_now() -> void:
	if not Net.is_online():
		return
	var rot := global_transform.basis.get_rotation_quaternion()
	var fl := lamp_bits
	if NET_SMOOTH:
		# the driver's own tick counter rides in the unused upper bits of the lamp number: the others
		# then know exactly how far apart two states were driven, however unevenly they arrive
		fl = (lamp_bits & 7) | ((Engine.get_physics_frames() & NET_TICK_MASK) << 3)
	for id in Net.targets():
		sent_n += 1
		_rpc_state.rpc_id(id, global_position, rot, linear_velocity, angular_velocity, steer, drift_amount, _rpm, fl)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_state(pos: Vector3, rot: Quaternion, lv: Vector3, av: Vector3, st: float, dr: float, rpm: float, fl: int) -> void:
	# authority moves between drivers; drop late packets from a previous driver instead of erroring
	if multiplayer.get_remote_sender_id() != get_multiplayer_authority():
		return
	if not (pos.is_finite() and lv.is_finite() and av.is_finite() and rot.is_finite() and is_finite(st) and is_finite(dr) and is_finite(rpm)):
		return
	if _nc_lag != Vector3.ZERO:
		# test only (--netlag): bad internet on one PC - this state is lost or arrives late
		if randf() * 100.0 < _nc_lag.z:
			return
		_lag_seq += 1
		var due := Time.get_ticks_usec() + int((_nc_lag.x + randf_range(-1.0, 1.0) * _nc_lag.y) * 1000.0)
		_lagq.append([due, _lag_seq, pos, rot, lv, av, st, dr, rpm, fl])
		return
	_take_state(pos, rot, lv, av, st, dr, rpm, fl)


func _take_state(pos: Vector3, rot: Quaternion, lv: Vector3, av: Vector3, st: float, dr: float, rpm: float, fl: int) -> void:
	if NET_SMOOTH and not _nc_old:
		_net_take((fl >> 3) & NET_TICK_MASK, pos, rot.normalized(), lv, av, st)
	else:
		_snaps.append([Time.get_ticks_msec() / 1000.0, pos, rot.normalized(), lv, av])
		if _snaps.size() > 30:
			_snaps.pop_front()
		steer = st
	drift_amount = dr
	_rpm = rpm
	lamp_bits = fl & 7
	is_burnout = (fl & 4) != 0


func _remote_update() -> void:
	if _snaps.is_empty():
		return
	var render_t := Time.get_ticks_msec() / 1000.0 - INTERP_DELAY
	while _snaps.size() > 2 and _snaps[1][0] <= render_t:
		_snaps.pop_front()
	var a: Array = _snaps[0]
	var pos: Vector3
	var rot: Quaternion
	if _snaps.size() >= 2 and render_t <= _snaps[1][0]:
		var bb: Array = _snaps[1]
		var t := clampf((render_t - a[0]) / maxf(bb[0] - a[0], 0.001), 0.0, 1.0)
		pos = (a[1] as Vector3).lerp(bb[1], t)
		rot = (a[2] as Quaternion).slerp(bb[2], t)
		_net_v = (a[3] as Vector3).lerp(bb[3], t)
	else:
		# extrapolate a little from the newest snapshot
		var last: Array = _snaps[-1]
		var dt := clampf(render_t - float(last[0]), 0.0, 0.25)
		pos = (last[1] as Vector3) + (last[3] as Vector3) * dt
		rot = last[2]
		_net_v = last[3]
	global_transform = Transform3D(Basis(rot), pos)
	var smoking := (drift_amount > 0.35 and _net_v.length() > 5.0) or is_burnout
	for p in smoke:
		(p as CPUParticles3D).emitting = smoking


## Once per drawn frame, before anything reads where this car is (also called by seat_transform,
## so a rider and the camera never see last frame's car).
func _net_frame() -> void:
	var f := Engine.get_process_frames()
	if f == _nc_frame or _nc_still:
		return
	_nc_frame = f
	if not _lagq.is_empty():
		_lag_release()
	var delta := get_process_delta_time()
	_nc_lt += delta
	if not NET_SMOOTH or _nc_old:
		return
	if not freeze or not Net.is_online() or is_multiplayer_authority():
		# mine: remember where it is, so a hand-over to another driver starts from here
		_nc_has = true
		_nc_raw_p = global_position
		_nc_raw_v = linear_velocity
		return
	if _nb.is_empty():
		return
	# the moment being shown runs on our own frame clock and is only nudged towards
	# "newest news minus NET_DELAY", so the car never speeds up and slows down between frames
	var want := _nc_lt + _nc_off - NET_DELAY
	if is_nan(_nc_play) or absf(want - _nc_play) > 0.3:
		_nc_play = want
		_nc_dbg.x += 1
	else:
		# the driver's PC may run a little slower or faster than ours: that part is learned (_nc_rate),
		# so the picture does not creep ahead of the news
		var err := want - _nc_play
		_nc_rate = clampf(_nc_rate + err * 1.5 * delta, -0.2, 0.2)
		_nc_play += delta * (1.0 + _nc_rate + clampf(err * 2.5, -0.15, 0.15))
	while _nb.size() > 2 and float(_nb[1][0]) <= _nc_play:
		_nb.pop_front()
	var a: Array = _nb[0]
	var pos: Vector3
	var rot: Quaternion
	var vel: Vector3
	var ahead := false
	var newest := float(_nb[-1][0])
	var hop := _nc_was_ahead and newest != _nc_newest   # news arrived while we were guessing ahead
	var jumped := false   # this picture the car was put somewhere else in one go (see below)
	var snapped := false  # ... and is shown there at once
	if _nb.size() >= 2 and _nc_play <= float(_nb[1][0]):
		var b: Array = _nb[1]
		var span := maxf(float(b[0]) - float(a[0]), 0.0001)
		var t := clampf((_nc_play - float(a[0])) / span, 0.0, 1.0)
		var p0: Vector3 = a[1]
		var p1: Vector3 = b[1]
		var v0: Vector3 = a[3]
		var v1: Vector3 = b[3]
		var chord := p1 - p0
		if span < 0.3 and (chord - (v0 + v1) * 0.5 * span).length() < 0.5 + chord.length() * 0.2:
			# normal driving: a curve through both states that also matches both speeds
			var t2 := t * t
			var t3 := t2 * t
			pos = p0 * (2.0 * t3 - 3.0 * t2 + 1.0) + v0 * (span * (t3 - 2.0 * t2 + t)) + p1 * (-2.0 * t3 + 3.0 * t2) + v1 * (span * (t3 - t2))
		else:
			pos = p0.lerp(p1, t)   # parked (states far apart in time) or a crash
		rot = (a[2] as Quaternion).slerp(b[2], t)
		vel = v0.lerp(v1, t)
		steer = lerpf(float(a[5]), float(b[5]), t)
		if chord.length() > 1.5 + maxf(v0.length(), v1.length()) * span * 1.5:
			# a jump its speed cannot explain: the car was put somewhere else (flip back, tow, garage,
			# tuning bay). It is never shown on the way - this copy is a solid body and would shove
			# whatever stands in between: first it is where it was, then where it is now.
			var side: Array = b if t > 0.5 else a
			pos = side[1]
			rot = side[2]
			vel = side[3]
			steer = float(side[5])
			jumped = t > 0.5
	else:
		# the news ran dry: carry on a little along the newest state's speed and spin
		_nc_dbg.y += 1
		var last: Array = _nb[-1]
		vel = last[3]
		var dt := clampf(_nc_play - float(last[0]), 0.0, NET_EXTRAP) if vel.length() > 0.5 else 0.0
		pos = (last[1] as Vector3) + vel * dt
		rot = last[2]
		if dt > 0.0 and _nb.size() >= 2:
			# it keeps turning the way it turned between the last two states, fading out (the spin
			# number of one single tick is too jumpy to trust for a quarter second)
			var prev: Array = _nb[-2]
			var sp := float(last[0]) - float(prev[0])
			if sp > 0.001 and sp < 0.3:
				rot = (prev[2] as Quaternion).slerp(last[2], 1.0 + 0.1 * (1.0 - exp(-dt / 0.1)) / sp).normalized()
		steer = float(last[5])
		ahead = true
	# after a long gap (or a new driver) the car is not snapped to the news: the difference to where
	# it was drawn fades out in about a fifth of a second
	if _nc_has:
		var gap := (pos - (_nc_raw_p + _nc_raw_v * delta)).length()
		if hop or gap > 0.5 + _nc_raw_v.length() * delta:
			_nc_dbg.z += 1
			if not jumped and gap < 3.0 + _nc_raw_v.length() * 0.25:
				# only what a late message can explain is faded
				_nc_fix_p = global_position + _nc_raw_v * delta - pos
				_nc_fix_q = (global_transform.basis.get_rotation_quaternion() * rot.inverse()).normalized()
			else:
				_nc_fix_p = Vector3.ZERO   # a real teleport: there at once, never dragged across
				_nc_fix_q = Quaternion.IDENTITY
				snapped = gap > 1.0
	var keep := exp(-delta / 0.07)
	_nc_fix_p *= keep
	_nc_fix_q = _nc_fix_q.slerp(Quaternion.IDENTITY, 1.0 - keep)
	_nc_has = true
	_nc_was_ahead = ahead
	_nc_newest = newest
	_nc_raw_p = pos
	_nc_raw_v = vel
	_net_v = vel
	var xf := Transform3D(Basis(_nc_fix_q * rot), pos + _nc_fix_p)
	if snapped and freeze and freeze_mode == RigidBody3D.FREEZE_MODE_KINEMATIC:
		# The physics engine gives a solid copy that is moved the speed of that move for one tick. For a
		# jump of many metres that speed is hundreds of m/s and kicks whatever touches the copy. So for
		# the jump itself the copy is a standing body: it is simply somewhere else, with no speed at all.
		freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		global_transform = xf
		force_update_transform()
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	else:
		global_transform = xf
	_animate_wheels(delta, true)
	var smoking := (drift_amount > 0.35 and _net_v.length() > 5.0) or is_burnout
	for p in smoke:
		(p as CPUParticles3D).emitting = smoking
	if ahead and _nc_play - newest > STILL_AFTER and vel.length_squared() < 0.0025 and not smoking and not _nc_probe and not rest_off \
			and _nc_lag == Vector3.ZERO and Game.driver_of(String(name)) == 0:
		_still_begin(pos, rot)


# A copy of somebody else's car that stands and has no news stops working too (nothing per picture). It is
# back at work when news arrives that says something new, or when somebody gets in or out.
const STILL_AFTER := 1.0
var _nc_still := false
var _still_us := 0


func _still_begin(pos: Vector3, rot: Quaternion) -> void:
	_nc_still = true
	_nc_fix_p = Vector3.ZERO
	_nc_fix_q = Quaternion.IDENTITY
	_net_v = Vector3.ZERO
	_nc_raw_v = Vector3.ZERO
	global_transform = Transform3D(Basis(rot), pos)
	_nb = [_nb[-1]]
	_model_at_rest()
	_apply_lamps()
	if _engine and _engine.playing:
		_engine.stop()
	_still_us = Time.get_ticks_usec()
	set_process(false)


## True while this car does nothing at all: parked and resting here, or the still copy of such a car.
func is_idle() -> bool:
	return resting or _nc_still


func _still_end() -> void:
	if not _nc_still:
		return
	_still_clock()
	_nc_still = false
	set_process(true)


## The copy's own clock (_nc_lt) is counted up picture by picture; while it stands that count is made up here.
func _still_clock() -> void:
	var now := Time.get_ticks_usec()
	_nc_lt += float(now - _still_us) / 1000000.0
	_still_us = now


var _nb: Array = []            # the driver's states: [time on the driver's tick clock, pos, rot, speed, spin, steer]
var _nb_tick := -1
var _nb_t := 0.0
var _nc_lt := 0.0              # this PC's frame clock
var _nc_off := 0.0             # driver's tick clock minus our frame clock, learned from the arrivals
var _nc_n := 0
var _nc_odd := 0
var _nc_play := NAN            # the moment (on the driver's clock) being shown
var _nc_rate := 0.0            # how much faster (+) or slower (-) the driver's clock runs than ours
var _nc_was_ahead := false
var _nc_newest := 0.0
var _nc_has := false
var _nc_raw_p := Vector3.ZERO
var _nc_raw_v := Vector3.ZERO
var _nc_fix_p := Vector3.ZERO
var _nc_fix_q := Quaternion.IDENTITY


func _net_reset() -> void:
	_still_end()
	_nb.clear()
	_nb_tick = -1
	_nc_n = 0
	_nc_odd = 0
	_nc_play = NAN
	_nc_rate = 0.0
	_nc_was_ahead = false


## A state from the driver, stamped with the driver's tick counter (not with "when it arrived":
## packets are read once a frame and the internet delivers unevenly, at 150 km/h one frame of
## that is 70 cm back and forth).
func _net_take(tick: int, pos: Vector3, rot: Quaternion, lv: Vector3, av: Vector3, st: float) -> void:
	var t := 0.0
	if _nb_tick >= 0:
		var d := (tick - _nb_tick) & NET_TICK_MASK
		if d == 0 or d > NET_TICK_MASK / 2:
			return   # the same or an older state
		t = _nb_t + float(d) / float(Engine.physics_ticks_per_second)
	_nb_tick = tick
	_nb_t = t
	if _nc_still and not _nb.is_empty():
		_still_clock()
		var was: Array = _nb[-1]
		if lv.length_squared() < 0.0025 and pos.distance_squared_to(was[1]) < 0.000004 and absf(rot.dot(was[2])) > 0.9999995:
			_nb.clear()   # "here I stand" from a resting car, and that is where it is shown: only the clock moves on
		else:
			_nb = [[t - SEND_FAST, was[1], was[2], Vector3.ZERO, Vector3.ZERO, was[5]]]   # it stood there until just now
			_still_end()
	_nb.append([t, pos, rot, lv, av, st])
	if _nb.size() > 40:
		_nb.pop_front()
	# how the driver's clock runs against ours: learned slowly, so one late packet changes nothing
	var s := t - _nc_lt
	if _nc_n == 0:
		_nc_off = s
		_nc_n = 1
	elif absf(s - _nc_off) > 0.4:
		_nc_odd += 1
		if _nc_odd >= 3:
			_nc_off = s
			_nc_n = 1
			_nc_odd = 0
	else:
		_nc_odd = 0
		_nc_n += 1
		_nc_off = lerpf(_nc_off, s, maxf(1.0 / float(_nc_n), 0.05))


# ------------------------------------------------------------------ test only: bad internet + measuring
# Flags after `--`: --netlag 60,40,3 (car states arrive 60 +/- 40 ms late, 3 % are lost),
# --netcar (print a [netcar] line: how evenly cars driven by others move on this screen),
# --netcar-old (this PC shows them the old way, for before / after runs).
static var _nc_flags := false
static var _nc_probe := false
static var _nc_old := false
static var _nc_lag := Vector3.ZERO
var _nc_frame := -1
var _lagq: Array = []
var _lag_seq := 0
var _lag_done := 0
var _pb: Dictionary = {}
var _nc_dbg := Vector3i.ZERO   # test counters: clock set anew, frames shown ahead of the news, blends started


static func _nc_read_flags() -> void:
	if _nc_flags:
		return
	_nc_flags = true
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--netcar":
			_nc_probe = true
		elif args[i] == "--netcar-old":
			_nc_old = true
		elif args[i] == "--norest":
			rest_off = true
		elif args[i] == "--ticks" and i + 1 < args.size():
			# test only: another physics rate, to compare how the cars drive (see tools/phys_check.gd)
			Engine.physics_ticks_per_second = clampi(int(args[i + 1]), 30, 240)
		elif args[i] == "--netlag" and i + 1 < args.size():
			var p := args[i + 1].split(",")
			if p.size() == 3:
				_nc_lag = Vector3(float(p[0]), float(p[1]), float(p[2]))


func _lag_release() -> void:
	var now := Time.get_ticks_usec()
	var keep: Array = []
	var due: Array = []
	for e: Array in _lagq:
		if int(e[0]) <= now:
			due.append(e)
		else:
			keep.append(e)
	_lagq = keep
	due.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	for e: Array in due:
		if int(e[1]) < _lag_done:
			continue   # overtaken on the way: the real channel throws such a state away too
		_lag_done = int(e[1])
		_take_state(e[2], e[3], e[4], e[5], e[6], e[7], e[8], e[9])


## How evenly a car driven by someone else moves on this screen. Every drawn frame above 72 km/h:
## the step it moved against the step a perfectly even car would have moved at that speed.
func _probe_frame(delta: float) -> void:
	if not Net.is_online() or is_multiplayer_authority() or not freeze or delta <= 0.0:
		_pb.erase("p")
		return
	var pos := global_position
	var yaw := global_transform.basis.get_euler().y
	if _pb.has("p") and _net_v.length() > 20.0:
		var step: Vector3 = pos - (_pb.p as Vector3)
		var want := _net_v.length() * delta
		var r: PackedFloat32Array = _pb.get("r", PackedFloat32Array())
		r.append(step.length() / want)
		_pb.r = r
		_pb.back = minf(float(_pb.get("back", 0.0)), step.dot(_net_v.normalized()))
		_pb.jump = maxf(float(_pb.get("jump", 0.0)), (step - _net_v * delta).length())
		var rate := angle_difference(float(_pb.yaw), yaw) / delta
		if _pb.has("rate"):
			var e := rad_to_deg(rate - float(_pb.rate)) * delta
			_pb.h2 = float(_pb.get("h2", 0.0)) + e * e
			if absf(e) > float(_pb.get("hmax", 0.0)):
				_pb.hmax = absf(e)
				_pb.hat = "%s at %.0f km/h" % [str(_nc_dbg), _net_v.length() * 3.6]
		_pb.rate = rate
		_pb.dt = float(_pb.get("dt", 0.0)) + delta
		_pb.dtmax = maxf(float(_pb.get("dtmax", 0.0)), delta)
	else:
		_pb.erase("rate")
	_pb.p = pos
	_pb.yaw = yaw


func netcar_summary() -> void:
	var r: PackedFloat32Array = _pb.get("r", PackedFloat32Array())
	if r.size() < 30:
		return
	var n := r.size()
	var mean := 0.0
	for x in r:
		mean += x
	mean /= n
	var vs := 0.0
	var offs: Array = []
	var uneven := 0
	for x in r:
		vs += (x - mean) * (x - mean)
		offs.append(absf(x - 1.0))
		if absf(x - 1.0) > 0.25:
			uneven += 1
	offs.sort()
	print("[netcar] %s mode=%s lag=%s frames=%d fps=%.0f worst_frame=%.0fms | step jitter sd=%.1f%% typical=%.1f%% 9in10=%.1f%% worst=%.0f%% uneven(>25%%)=%.1f%% | biggest backward step=%.2fm biggest jump=%.2fm | heading jitter rms=%.3fdeg max=%.2fdeg" % [
		name, "smooth" if (NET_SMOOTH and not _nc_old) else "old", str(_nc_lag) if _nc_lag != Vector3.ZERO else "none", n, n / maxf(float(_pb.dt), 0.001), float(_pb.dtmax) * 1000.0,
		sqrt(vs / n) * 100.0, float(offs[n / 2]) * 100.0, float(offs[n * 9 / 10]) * 100.0, float(offs[n - 1]) * 100.0, 100.0 * uneven / n,
		-float(_pb.get("back", 0.0)), float(_pb.get("jump", 0.0)), sqrt(float(_pb.get("h2", 0.0)) / n), float(_pb.get("hmax", 0.0))])
	if NET_SMOOTH and not _nc_old:
		print("[netcar] %s detail: clock set anew %d x, frames shown ahead of the news %d, blends %d, worst heading frame at counters %s" % [name, _nc_dbg.x, _nc_dbg.y, _nc_dbg.z, str(_pb.get("hat", "-"))])
	_pb.clear()


func _exit_tree() -> void:
	if resting:
		resting = false
		rest_count -= 1
	if _nc_probe:
		netcar_summary()
