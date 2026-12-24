class_name VehicleKits
extends RefCounted
## Bolt-on details for the player vehicles (assets/models/vehicle_kits, made in Blender):
## every car wears a soft snow cap; garage upgrades show their parts (hood scoop, twin exhaust,
## roof rack, snow chains, rally light bar) and the festive kit adds antlers, a glowing red nose,
## roof string lights and a grille wreath. Positions come from kits.json, measured per body.

const DIR := "res://assets/models/vehicle_kits/"
static var _kits: Dictionary = {}


static func _data() -> Dictionary:
	if _kits.is_empty() and FileAccess.file_exists(DIR + "kits.json"):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "kits.json"))
		if d is Dictionary and (d as Dictionary).get("kits") is Dictionary:
			_kits = d.kits
	return _kits


## Which kits a vehicle wears for its upgrade levels.
static func kits_for(up: Dictionary) -> Array[String]:
	var out: Array[String] = ["roof_snow_cap_<stem>"]
	var fest := int(up.get("festive", 0))
	if fest >= 1:
		out.append_array(["antlers", "red_nose"])
	if fest >= 2:
		out.append_array(["string_lights_roof_<stem>", "wreath_grille"])
	if int(up.get("engine", 0)) >= 1:
		out.append("hood_scoop")
	if int(up.get("engine", 0)) >= 2:
		out.append("chrome_exhaust_twin")
	if int(up.get("cargo", 0)) >= 1:
		out.append("roof_rack_presents")
	if int(up.get("tires", 0)) >= 2:
		out.append("snow_chain_ring")
	if int(up.get("suspension", 0)) >= 2:
		out.append("roof_light_bar")
	return out


static func dress(v: Vehicle, up: Dictionary) -> Node3D:
	var data := _data()
	if data.is_empty() or v.model == null:
		return null
	var stem := String(v.def.get("model", "")).get_file().get_basename()
	var root := Node3D.new()
	root.name = "Kits"
	v.model.add_child(root)
	# snow chains live on the wheel pivots (they spin, steer and ride the suspension with the tyre)
	for w in v.wheels:
		for ch in (w.node as Node3D).get_children():
			if String(ch.name).begins_with("KitChain"):
				ch.queue_free()
	for kit in kits_for(up):
		var entry: Dictionary = data.get(kit, {})
		var bodies: Variant = entry.get("bodies", {})
		if not (bodies is Dictionary) or not (bodies as Dictionary).has(stem):
			continue
		var placements: Variant = bodies[stem]
		if placements is Dictionary:
			placements = [placements]
		for pl in placements:
			var p: Dictionary = pl
			var file := String(p.get("file", entry.get("file", "")))
			if file == "" or not ResourceLoader.exists(DIR + file):
				continue
			var m := Props.load_model(DIR + file, 1.0, 0.0)
			if m == null:
				continue
			var pos: Array = p.get("pos", [0, 0, 0])
			var rot: Array = p.get("rot_deg", [0, 0, 0])
			var sc: Array = p.get("scale", [1, 1, 1])
			var at := Vector3(pos[0], pos[1], pos[2])
			var wi := _nearest_wheel(v, at) if kit == "snow_chain_ring" else -1
			if wi >= 0:
				var pivot: Node3D = v.wheels[wi].node
				m.name = "KitChain"
				pivot.add_child(m)
				at -= Vector3(pivot.position.x, float(v.wheels[wi].rest_y), pivot.position.z)
			else:
				m.name = kit.replace("<stem>", stem)
				root.add_child(m)
			m.position = at
			m.rotation_degrees = Vector3(rot[0], rot[1], rot[2])
			m.scale = Vector3(sc[0], sc[1], sc[2])
	# the sports sedan already has a spoiler; nothing else to hide for now
	return root


static func _nearest_wheel(v: Vehicle, at: Vector3) -> int:
	var best := -1
	var best_d := 0.6
	for i in v.wheels.size():
		var n := v.wheels[i].node as Node3D
		var d := Vector3(n.position.x, float(v.wheels[i].rest_y), n.position.z).distance_to(at)
		if d < best_d:
			best_d = d
			best = i
	return best
