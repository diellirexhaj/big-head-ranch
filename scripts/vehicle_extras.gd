class_name VehicleExtras
extends Node
## Looks for the project-made vehicles (party bus, monster truck, quad ...), driven by the material
## names in the model:
##   glass      -> window glass (Toon.glass_mat: tinted, sky sheen, riders show through)
##   light      -> the snowmobile windscreen, same glass
##   lamp       -> headlight lens, glows when the lights are on
##   tail       -> tail light, glows with the lights and brighter while slowing down
##   bulb_r/g/y -> party bulbs that twinkle in turn
## Local and visual only: nothing here is networked or saved. Models without these names get no node.

const SLOTS := ["glass", "lamp", "tail", "bulb_r", "bulb_g", "bulb_y"]
const TICK := 0.05

const GLASS_NAMES := {"glass": 0.1, "light": 0.9}   # material name -> room around the panes (the snowmobile windscreen is "light")

var veh: Vehicle
var _surf: Dictionary = {}   # slot -> Array of [MeshInstance3D, surface index]
var _last: Dictionary = {}   # slot -> last strength sent
var _t := 0.0
var _tick := 0.0
var _refresh := 0.0
var _prev_speed := 0.0
var _brake := 0.0


static func glass_material() -> Material:
	return Toon.glass_mat()


## Call once after the model went through Toon.apply().
static func attach(v: Vehicle) -> void:
	if v == null or v.model == null:
		return
	var found: Dictionary = {}
	for n in Toon._all_meshes(v.model):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var mname := src.resource_name.to_lower() if src else ""
			if not SLOTS.has(mname) and not GLASS_NAMES.has(mname):
				continue
			if GLASS_NAMES.has(mname):
				mi.set_surface_override_material(s, glass_material())
				Toon.fit_glass(mi, _surface_box(mi.mesh, s), float(GLASS_NAMES[mname]))
				continue
			var cur := mi.get_surface_override_material(s)
			if cur is ShaderMaterial:
				mi.set_surface_override_material(s, (cur as ShaderMaterial).duplicate())
			if not found.has(mname):
				found[mname] = []
			(found[mname] as Array).append([mi, s])
	if found.is_empty():
		return
	var ex := VehicleExtras.new()
	ex.name = "Extras"
	ex.veh = v
	ex._surf = found
	v.add_child(ex)


## Bounds of one surface of a mesh (cached per mesh): the cabin box for the glass.
static var _box_cache: Dictionary = {}
static func _surface_box(mesh: Mesh, s: int) -> AABB:
	var key := "%d|%d" % [mesh.get_instance_id(), s]
	if _box_cache.has(key):
		return _box_cache[key]
	var box := AABB()
	var arr := mesh.surface_get_arrays(s)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] if arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] != null else PackedVector3Array()
	for i in vs.size():
		box = AABB(vs[i], Vector3.ZERO) if i == 0 else box.expand(vs[i])
	_box_cache[key] = box
	return box


func _process(delta: float) -> void:
	_t += delta
	_tick -= delta
	if _tick > 0.0 or veh == null:
		return
	var dt := TICK - _tick
	_tick = TICK
	_refresh -= dt
	if _refresh <= 0.0:
		_refresh = 1.0
		_last.clear()  # a repaint swaps the materials: send everything again now and then
	var vname := String(veh.name)
	var driven := Game.driver_of(vname) != 0
	var lit := veh.lights_on or (driven and Game.is_night())
	if not veh.headlights.is_empty() and (veh.headlights[0] as Node3D).visible:
		lit = true
	# brake glow from how hard the vehicle is slowing, so it also shows on other players' cars
	var speed := veh.net_velocity().length()
	var decel := (_prev_speed - speed) / maxf(dt, 0.001)
	_prev_speed = speed
	# lamp_bits come with the vehicle state, so every player sees the same brake lights
	var braking := (veh.lamp_bits & 1) != 0 or (driven and speed > 0.6 and (decel > 2.2 or veh.brake > 0.2))
	lit = lit or (veh.lamp_bits & 2) != 0
	_brake = move_toward(_brake, 1.0 if braking else 0.0, dt * 9.0)
	_glow("lamp", 2.8 if lit else 0.0)
	_glow("tail", maxf(1.1 if lit else 0.0, _brake * 3.0))
	var base := 1.3 if Game.is_night() else 0.7
	var rate := 3.2 if driven else 1.4
	_glow("bulb_r", base + 0.9 * maxf(0.0, sin(_t * rate)))
	_glow("bulb_y", base + 0.9 * maxf(0.0, sin(_t * rate + 2.1)))
	_glow("bulb_g", base + 0.9 * maxf(0.0, sin(_t * rate + 4.2)))


func _glow(slot: String, strength: float) -> void:
	if not _surf.has(slot):
		return
	strength = snappedf(strength, 0.05)
	if _last.has(slot) and is_equal_approx(float(_last[slot]), strength):
		return
	_last[slot] = strength
	for e in _surf[slot]:
		var mi := e[0] as MeshInstance3D
		if not is_instance_valid(mi):
			continue
		var m := mi.get_surface_override_material(int(e[1])) as ShaderMaterial
		if m == null:
			continue
		m.set_shader_parameter("emission_color", m.get_shader_parameter("albedo"))
		m.set_shader_parameter("emission_strength", strength)
