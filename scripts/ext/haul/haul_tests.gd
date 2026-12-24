class_name HaulTests
extends RefCounted
## Haul seat: rule checks for the unit tests (no world needed). Empty list = all passed.


static func run() -> Array:
	var bad: Array = []
	var keep := HaulExt.state()
	# --- the stub contract still holds
	if HaulExt.slots("no such car") != 0:
		bad.append("haul: an unknown vehicle has 0 slots")
	if HaulExt.trailer_of("no such car") != "":
		bad.append("haul: nothing is hitched to an unknown vehicle")
	# --- every trailer of the design has its drawing numbers
	for t: String in Defs.FULL_TRAILERS:
		if not HaulDefs.TRAILERS.has(t):
			bad.append("haul: no drawing numbers for %s" % t)
			continue
		if HaulDefs.coupler(t).z >= -1.0:
			bad.append("haul: %s's hook must be in front (-z)" % t)
		var vd := HaulDefs.vehicle_def(t)
		if String(vd.get("name", "")) == "" or not (vd.get("cargo_bed") is Dictionary):
			bad.append("haul: %s has no name or bed" % t)
	if HaulDefs.is_trailer("bramble") or not HaulDefs.is_trailer("trailer_stock"):
		bad.append("haul: is_trailer mixes up cars and trailers")
	if not HaulDefs.tows("bramble") or HaulDefs.tows("zephyr"):
		bad.append("haul: the pickup tows, the coupe does not")
	# --- the rail rule: straight stays straight, a hard turn never passes 60 degrees, backing up straightens out
	var L := 3.7
	var yaw := 0.0
	var axle := Vector2(0, L)
	var ball := Vector2.ZERO
	var cyaw := 0.0
	for i in 400:   # 40 m straight ahead (-z)
		var nb := ball + Vector2(0, -0.1)
		yaw = HaulTrailer.step(yaw, axle, nb, cyaw, 0.1)
		ball = nb
		axle = ball - Vector2(-sin(yaw), -cos(yaw)) * L
	if absf(angle_difference(cyaw, yaw)) > 0.001:
		bad.append("haul: straight driving bends the trailer (%.4f rad)" % angle_difference(cyaw, yaw))
	var worst := 0.0
	for i in 300:   # a tight circle of 4 m radius: the car turns 0.025 rad per step
		cyaw += 0.025
		var nb := ball + Vector2(-sin(cyaw), -cos(cyaw)) * 0.1
		yaw = HaulTrailer.step(yaw, axle, nb, cyaw, 0.1)
		ball = nb
		axle = ball - Vector2(-sin(yaw), -cos(yaw)) * L
		worst = maxf(worst, absf(angle_difference(cyaw, yaw)))
	if worst > HaulDefs.TOW_MAX_ANGLE + 0.0001:
		bad.append("haul: the angle passed 60 degrees (%.1f)" % rad_to_deg(worst))
	if worst < deg_to_rad(20.0):
		bad.append("haul: a tight circle should swing the trailer out (%.1f deg)" % rad_to_deg(worst))
	var before := absf(angle_difference(cyaw, yaw))
	for i in 100:   # back up 10 m holding straight
		var nb := ball - Vector2(-sin(cyaw), -cos(cyaw)) * 0.1
		yaw = HaulTrailer.step(yaw, axle, nb, cyaw, -0.1)
		ball = nb
		axle = ball - Vector2(-sin(yaw), -cos(yaw)) * L
	var after := absf(angle_difference(cyaw, yaw))
	if after > before * 0.2:
		bad.append("haul: backing up straight should straighten it (%.2f -> %.2f)" % [before, after])
	# --- the state survives a round trip, and junk is dropped
	HaulExt.apply_state({"v": 1, "hitch": {"V7": "V1", "bad": 5}, "phi": {"V7": 0.2, "x": "y"}, "ramp": {"V7": true},
		"lot": {"V7": "market"}, "rent": {"V7": 3}, "park": {"V8": [1, 2, 3, 0.5, 0.0, 0.0], "V9": [1, 2]}, "old": "V1", "restored": false})
	var s := HaulExt.state()
	if (s.hitch as Dictionary).size() != 1 or String(s.hitch.get("V7", "")) != "V1" or not is_equal_approx(float(s.phi.get("V7", 0.0)), 0.2):
		bad.append("haul: hitch / angle lost in the state round trip")
	if (s.park as Dictionary).size() != 1 or not (s.ramp as Dictionary).has("V7") or int(s.rent.get("V7", 0)) != 3 or String(s.old) != "V1":
		bad.append("haul: park / ramp / rent / Grandpa's pickup lost in the state round trip")
	if HaulExt.trailer_of("V1") != "V7" or HaulExt.car_of("V7") != "V1":
		bad.append("haul: trailer_of / car_of do not read the hitch")
	HaulExt.apply_state({"phi": {"V7": 9.0}})
	if absf(float(HaulExt.phis.get("V7", 0.0))) > HaulDefs.TOW_MAX_ANGLE + 0.0001:
		bad.append("haul: an angle from a save is held to 60 degrees")
	HaulExt.apply_state(keep)
	return bad
