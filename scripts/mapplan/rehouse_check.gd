extends RefCounted
## Checks of the re-housing recipe (docs/full/MAP_PLAN.md section 5), run by the unit tests:
## without the new map every re-housed place keeps today's numbers exactly; with it, each stands on its pad with
## its door on the plan's door line, looking at its street, and the town's door spots (SHOP_SPOTS) follow.
## Loaded by path (no class name): (load("res://scripts/mapplan/rehouse_check.gd") as GDScript).call("selftest")

const Cave := preload("res://scripts/ext/cave/cave_build.gd")


static func selftest() -> Array:
	var bad: Array = []
	var was := MapPlan.on()
	# ---------------------------------------------------------------- today's map: nothing moves
	MapPlan.force(false)
	MapBuilder._rehouse_shop_spots()
	if str(MapBuilder.SHOP_SPOTS) != str(MapBuilder.SHOP_SPOTS_TODAY):
		bad.append("rehouse: SHOP_SPOTS differ from today's without the new map")
	for id: String in MapPlan.TODAY_FRAMES:
		if MapPlan.rehoused(id) or MapPlan.rehouse_xf(id) != Transform3D.IDENTITY or MapPlan.from_today(id, Vector3(5, 1, 7)) != Vector3(5, 1, 7):
			bad.append("rehouse: '%s' is moved without the new map" % id)
	if Cave.world(Cave.MOUTH).distance_to(Vector3(0.0, Cave.L, -404.0)) > 0.01:
		bad.append("rehouse: the cave mouth is not at (0, %.0f, -404) without the new map" % Cave.L)
	# ---------------------------------------------------------------- the new map: each on its pad, door to its street
	MapPlan.force(true)
	MapBuilder._rehouse_shop_spots()
	for id: String in MapPlan.TODAY_FRAMES:
		if not MapPlan.rehoused(id):
			bad.append("rehouse: '%s' has a today frame but no place in the plan" % id)
			continue
		var lot := MapPlan.lot(String(MapPlan.place(id)["lot"]))
		var door := MapPlan.door(String(lot["id"]))
		var fc: Array = lot["face"]   # the way the lot's door looks: at its street
		var to_street := Vector3(float(fc[0]), 0.0, float(fc[1])).normalized()
		var f: Array = MapPlan.TODAY_FRAMES[id]
		var front := MapPlan.dir_from_today(id, Basis(Vector3.UP, float(f[2])) * Vector3(0, 0, 1))
		if front.dot(to_street) < 0.95:
			bad.append("rehouse: '%s' does not look at its street on the new map" % id)
		var floor_y := MapPlan.from_today(id, Vector3(float(f[0]), float(f[3]) if f.size() > 3 else 0.0, float(f[1]))).y
		if absf(floor_y - (door.y)) > 0.05:
			bad.append("rehouse: the floor of '%s' is at %.2f, its pad at %.2f" % [id, floor_y, door.y])
	# the cinema's front wall, the cave's mouth: on the plan's door line
	var cin := MapPlan.from_today("cinema", Vector3(252.0, 0.0, 253.0))
	var cd := MapPlan.door("cinema")
	if Vector2(cin.x - cd.x, cin.z - cd.z).length() > 0.5:
		bad.append("rehouse: the cinema's doors stand %.1f m from the plan's door" % Vector2(cin.x - cd.x, cin.z - cd.z).length())
	var mouth := Cave.world(Cave.MOUTH)
	var cl := MapPlan.lot(String(MapPlan.place("cavebar")["lot"]))
	var md := MapPlan.anchor("cavebar") * Vector3(0.0, 0.0, float(cl["bld"]["d"]) * 0.5 - 14.0)   # 14 m behind the door line: the end of the forecourt
	if Vector2(mouth.x - md.x, mouth.z - md.z).length() > 0.5 or absf(mouth.y - md.y) > 0.05:
		bad.append("rehouse: the cave mouth %s is not at the end of its 14 m forecourt %s" % [str(mouth), str(md)])
	if Cave.local(Cave.world(Vector3(1, 2, 3))).distance_to(Vector3(1, 2, 3)) > 0.001:
		bad.append("rehouse: the cave's world() and local() do not undo each other")
	# the hardware store's door spot (SHOP_SPOTS) is in front of its pad, off the carriageway
	var hs: Array = MapBuilder.SHOP_SPOTS["hardware"]
	var hd := MapPlan.door("hardware")
	var hp := Vector2(float(hs[0]), float(hs[1]))
	if hp.distance_to(Vector2(hd.x, hd.z)) > 6.0 or MapPlan.on_road(hp.x, hp.y) or int(hs[2]) == 0:
		bad.append("rehouse: the hardware store's door spot %s is not at its pad's door %s" % [str(hp), str(hd)])
	var outside := StoreInteriors.outside("hardware")
	if Vector2(outside.x - hd.x, outside.z - hd.z).length() > 8.0 or MapPlan.on_road(outside.x, outside.z):
		bad.append("rehouse: leaving the hardware store puts you at %s, not at its door %s" % [str(outside), str(hd)])
	for id: String in MapBuilder.SHOP_SPOTS_TODAY:
		if not MapPlan.rehoused(id) and str(MapBuilder.SHOP_SPOTS[id]) != str(MapBuilder.SHOP_SPOTS_TODAY[id]):
			bad.append("rehouse: shop '%s' moved although it is not re-housed" % id)
	# --- rh1 seat --- every re-housed town shop's door spot, the pumps, the town square: at their pads, off the street
	for id: String in MapBuilder.SHOP_SPOTS_TODAY:
		if not MapPlan.rehoused(id):
			continue
		var sp: Array = MapBuilder.SHOP_SPOTS[id]
		var dd := MapPlan.door(id)
		if Vector2(float(sp[0]), float(sp[1])).distance_to(Vector2(dd.x, dd.z)) > 12.0 or MapPlan.on_road(float(sp[0]), float(sp[1])):
			bad.append("rehouse: the door spot of '%s' %s is not at its pad's door %s" % [id, str(sp), str(dd)])
		var pp := Defs.pallet_pos(id)   # its goods pallet: on its pad, never in the street
		if MapPlan.on_road(pp.x, pp.z, 1.2):
			bad.append("rehouse: the pallet of '%s' at %s stands in the street" % [id, str(pp.snappedf(0.1))])
	for gi in 2:
		var gid := "gas" if gi == 0 else "gas2"
		var gp: Vector3 = MapBuilder.GAS_SPOTS[gi]
		if MapPlan.rehoused(gid) and Vector2(gp.x, gp.z).distance_to(Vector2(MapPlan.door(gid).x, MapPlan.door(gid).z)) > 14.0:
			bad.append("rehouse: the pumps of '%s' are not at its pad" % gid)
	if MapPlan.rehoused("xmasmarket") and MapBuilder.TREE_DROP.distance_to(MapPlan.door("xmasmarket")) > 16.0:
		bad.append("rehouse: the tree drop-off %s is not at the Christmas market's pad" % str(MapBuilder.TREE_DROP))
	# --- end rh1 seat ---
	MapPlan.force(was)
	MapBuilder._rehouse_shop_spots()
	return bad
