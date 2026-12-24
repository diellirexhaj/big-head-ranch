class_name CarintExt
extends RefCounted
## Feature seat "carint": modelled car cabins (dashboard, steering wheel, seats ...) and the view from the seat.
## The cabin of one car is scripts/ext/carint/car_interior.gd (CarInterior), the camera is cockpit_cam.gd
## (CockpitCam), the picture tours are carint_shots.gd. Nothing here is world state: no requests, nothing saved,
## nothing sent - so this board only carries the on/off switch, the self-check and the tours.

## false = every car keeps the old box seats and V stays a plain first-person view.
const ON := true


## `--shot ext_carint...` (see scripts/ext/carint/carint_shots.gd for the modes).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await CarintShots.run(mode, main, player)


## Rule checks (array of failure texts, empty = pass).
static func selftest() -> Array:
	var bad: Array = []
	var meta := CarInterior.meta()
	if meta.is_empty():
		bad.append("assets/models/car_interiors/interiors.json is missing or empty")
	for vtype: String in meta:
		var of: String = str((meta[vtype] as Dictionary).get("of", vtype))
		if of != vtype and not meta.has(of):
			bad.append("cabin variant %s of %s, which has no cabin" % [vtype, of])
		if not Defs.VEHICLES.has(of):
			bad.append("interiors.json lists the unknown car type %s" % vtype)
			continue
		if not ResourceLoader.exists(CarInterior.DIR + vtype + ".glb"):
			bad.append("no cabin model for %s" % vtype)
			continue
		var m: Dictionary = meta[vtype]
		var parts: Array = m.get("parts", [])
		if not parts.has("static"):
			bad.append("%s cabin has no part 'static'" % vtype)
		if bool(m.get("has_wheel", true)):   # (the snowmobile keeps the handlebars of its own model)
			if not parts.has("wheel"):
				bad.append("%s cabin has no part 'wheel'" % vtype)
			var w: Dictionary = m.get("wheel", {})
			var r := float(w.get("r", 0.0))
			if r < 0.1 or r > 0.3:
				bad.append("%s steering wheel radius %.2f m is not a steering wheel" % [vtype, r])
		if int(m.get("tris", 0)) > 12000:
			bad.append("%s cabin has %d triangles (limit 12000)" % [vtype, int(m.get("tris", 0))])
	# the deck cut only ever removes flat faces at its own height
	var cut := {"y": 1.28, "x": 0.9, "z": [-1.0, 1.0]}
	if not CarInterior.tri_cut(cut, Vector3(0, 1.28, 0), Vector3(0.5, 1.28, 0.5), Vector3(-0.5, 1.28, 0.2)):
		bad.append("tri_cut misses a deck triangle")
	if CarInterior.tri_cut(cut, Vector3(0, 1.28, 0), Vector3(0.5, 1.5, 0.5), Vector3(-0.5, 1.28, 0.2)):
		bad.append("tri_cut removes a face that is not flat on the deck")
	return bad
