extends RefCounted
## Unit checks of the map screen's data, routes and pins on both maps (ui1 seat). Called from NavExt.selftest().

const MapData := preload("res://scripts/ext/playui/map_data.gd")
const MapPins := preload("res://scripts/ext/playui/map_pins.gd")


static func fails() -> Array:
	var out: Array = []
	var was := MapPlan.on()
	for nm: bool in [false, true]:
		MapPlan.force(nm)
		MapData.reset()
		var tag := "new map" if nm else "today's map"
		var pl := MapData.places()
		var min_places := 40 if nm else 20
		if pl.size() < min_places:
			out.append("%s: only %d places on the map screen" % [tag, pl.size()])
		if MapData.roads().size() < (100 if nm else 10):
			out.append("%s: only %d roads on the map screen" % [tag, MapData.roads().size()])
		for chip: String in ["ranch", "shops", "food", "fun", "work"]:
			if MapData.count(chip) < 1:
				out.append("%s: the '%s' chip has nothing to show" % [tag, chip])
		var b := MapData.bounds()
		for p: Dictionary in pl:
			if not b.has_point(p.pos):
				out.append("%s: %s lies outside the map" % [tag, String(p.name)])
				break
			if String(p.name) == "" or String(p.glyph) == "" or not MapData.CHIPS.has(String(p.chip)):
				out.append("%s: a place row is incomplete: %s" % [tag, str(p)])
				break
		# a route between two places far apart follows the roads and is no shorter than a straight line
		if pl.size() >= 2:
			var a: Vector2 = pl[0].pos
			var z: Vector2 = pl[0].pos
			for p2: Dictionary in pl:
				if (p2.pos as Vector2).distance_to(a) > z.distance_to(a):
					z = p2.pos
			var r := MapData.route(a, z)
			if r.size() < 3 or r[0] != a or r[r.size() - 1] != z:
				out.append("%s: no road route from %s to %s (%d points)" % [tag, str(a), str(z), r.size()])
			elif MapData.length(r) < a.distance_to(z) - 0.5:
				out.append("%s: a route is shorter than the straight line" % tag)
		if nm and MapData.area_at(Vector2(float(MapPlan.place("diner").get("x", 0.0)), float(MapPlan.place("diner").get("z", 0.0)))) != "Old Town":
			out.append("new map: the diner is not in Old Town on the map card")
	MapPlan.force(was)
	MapData.reset()
	if MapData.dist_text(243.0) != "240 m" or MapData.dist_text(1400.0) != "1.4 km":
		out.append("map distance text is wrong: %s / %s" % [MapData.dist_text(243.0), MapData.dist_text(1400.0)])
	if MapData.time_text(1400.0) != "3 min by car - 17 min walking":
		out.append("map drive time is wrong: %s" % MapData.time_text(1400.0))
	# pins: host checks the slot and the spot, the oldest pin is replaced, state survives a round trip
	var keep := MapPins.state()
	MapPins.apply_state({})
	var me := Net.player_name(1)
	MapPins.handle(1, [0, 10.0, 20.0])
	MapPins.handle(1, [7, 0.0, 0.0])
	MapPins.handle(1, [1, 99999.0, 0.0])
	MapPins.handle(1, [2, "x", 0.0])
	if MapPins.of_name(me).size() != 1:
		out.append("map pins: a bad request was taken (%d pins)" % MapPins.of_name(me).size())
	var st := MapPins.state()
	MapPins.apply_state({})
	MapPins.apply_state(JSON.parse_string(JSON.stringify(st)))
	if MapPins.of_name(me).size() != 1 or (MapPins.of_name(me)[0].pos as Vector2).distance_to(Vector2(10, 20)) > 0.2:
		out.append("map pins do not survive a save")
	MapPins.handle(1, [0])
	if MapPins.of_name(me).size() != 0:
		out.append("map pins: removing a pin did not work")
	MapPins.apply_state({"pins": {"x": [[0, "a", 1, 2], [9, 1, 1, 1], "junk"]}, "seq": "z"})
	if MapPins.of_name("x").size() != 0:
		out.append("map pins: a broken save was taken")
	MapPins.apply_state(keep)
	return out
