extends RefCounted
## --- rh2 seat --- Fishing on the new map (Evergreen Valley): ice-fishing huts out on the plan's Glimmerfrost Lake
## (away from the rink and its path, away from the river mouths) and a few holes on the frozen Silverrun close to a
## road. They use the game's one fishing system: MapDense.fish_spots() answers with these spots on the new map, so the
## holes (FishingSession.build_holes), the host's catch check (Game "fish_catch") and the friends' rod view all follow;
## this file adds the huts, the "E: Ice fish" prompts and the map names. Loaded by path (no class_name).

const Geo := preload("res://scripts/ext/winter/winter_geo.gd")
const HUT_TRIES := [[-2.45, -11.0], [-1.95, -10.0], [-1.05, -11.0], [-0.6, -10.0], [2.95, -11.0], [2.7, -12.0], [-2.9, -10.0]]
const HUTS := 4
const RIVER_SPOTS := 3

static var _spots: Array[Vector3] = []
static var _river: Array[Vector3] = []
static var _done := false


## Every fishing hole of the new map: the lake huts' holes first, then the river holes (world points on the ice).
static func spots() -> Array[Vector3]:
	_pick()
	return _spots


## The river holes alone.
static func river_spots() -> Array[Vector3]:
	_pick()
	return _river


static func _pick() -> void:
	if _done:
		return
	_done = true
	Geo.sync()
	if not Geo.PLAN_LAKE:
		return
	# --- lake huts: on the ice, clear of the rink (plus 20 m), its path and the two river mouths
	var keep_out := Rect2()
	var path_pts: Array = []
	for f: Dictionary in MapPlan.features():
		if String(f.get("id", "")) == "rink_ice" and f.get("rect") is Array:
			var r: Array = f["rect"]
			keep_out = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])).grow(20.0)
		if String(f.get("id", "")) == "rink_path" and f.get("pts") is Array:
			path_pts = f["pts"]
	var mouths: Array[Vector2] = []
	for rv: Dictionary in (MapPlan.data().get("water", {}) as Dictionary).get("rivers", []):
		var pts: Array = rv["pts"]
		for q: Array in [pts[0], pts[pts.size() - 1]]:
			mouths.append(Vector2(float(q[0]), float(q[1])))
	var huts: Array = []
	for t: Array in HUT_TRIES:
		if huts.size() >= HUTS:
			break
		var hut := Geo.lake_point(float(t[0]), float(t[1]))
		var hole := Geo.lake_point(float(t[0]), float(t[1]) - 2.6)
		var ok := MapPlan.water_at(hut.x, hut.y) == "lake" and MapPlan.water_at(hole.x, hole.y) == "lake"
		ok = ok and not keep_out.has_point(hut) and not keep_out.has_point(hole)
		for m: Vector2 in mouths:
			ok = ok and hut.distance_to(m) > 45.0
		for q: Array in path_pts:
			ok = ok and hut.distance_to(Vector2(float(q[0]), float(q[1]))) > 25.0
		if ok:
			huts.append(t)
	Geo.LAKE_HUTS = huts
	for h: Vector2 in Geo.lake_holes():
		_spots.append(Vector3(h.x, Geo.LAKE_ICE_Y, h.y))
	# --- river holes: a few metres in from a bank that has a road close by (not under a bridge), far apart
	for rv: Dictionary in (MapPlan.data().get("water", {}) as Dictionary).get("rivers", []):
		var pts: Array = rv["pts"]
		var w := float(rv.get("w", 20.0))
		var i := 2
		while i < pts.size() - 2 and _river.size() < RIVER_SPOTS:
			var c := Vector2(float(pts[i][0]), float(pts[i][1]))
			var t := (Vector2(float(pts[i + 1][0]), float(pts[i + 1][1])) - Vector2(float(pts[i - 1][0]), float(pts[i - 1][1]))).normalized()
			var n := Vector2(-t.y, t.x)
			for side: float in [1.0, -1.0]:
				var sp := c + n * side * (w * 0.5 - 3.5)
				var bank := c + n * side * (w * 0.5 + 6.0)
				var rd := MapPlan.road_dist(bank.x, bank.y)
				var far_ok := true
				for o: Vector3 in _river:
					far_ok = far_ok and Vector2(o.x, o.z).distance_to(sp) > 220.0
				var lk := Vector2((sp.x - Geo.LAKE_C.x) / Geo.LAKE_R.x, (sp.y - Geo.LAKE_C.y) / Geo.LAKE_R.y).length()
				if far_ok and lk > 1.25 and MapPlan.water_at(sp.x, sp.y) == "river" and rd > 6.0 and rd < 40.0 and MapPlan.road_dist(sp.x, sp.y) > 12.0:
					_river.append(Vector3(sp.x, MapPlan.surface_height(sp.x, sp.y), sp.y))
					break
			i += 3
	_spots.append_array(_river)
	print("[rh2] fishing: %d lake huts, %d river holes" % [huts.size(), _river.size()])


## The huts on the lake (WinterLake's hut, its hole drawn by FishingSession.build_holes) and the "E: Ice fish"
## prompt at every hole of the new map. Called by WinterBuild on the new map, with the rink's controller (roofs).
static func build(root: Node3D, ctrl: Node3D) -> void:
	_pick()
	if _spots.is_empty():
		return
	var WL: GDScript = load("res://scripts/ext/winter/winter_lake.gd")
	var B: GDScript = load("res://scripts/ext/winter/winter_build.gd")
	var part := MapPlan.part_root(root, "PlanCountry")
	var v := Node3D.new()
	v.name = "PlanPlace_fishing"
	part.add_child(v)
	var st := Props.vc_begin()
	var st2 := Props.vc_begin()
	var glow := Props.vc_begin()
	var body: StaticBody3D = B.call("_body", v)
	for i in Geo.LAKE_HUTS.size():
		WL.call("_fishing_hut", v, st, st2, glow, body, i)
		var hh: Array = Geo.LAKE_HUTS[i]
		var hq := Geo.lake_point(float(hh[0]), float(hh[1]))
		var hn := Geo.lake_normal(float(hh[0]))
		if ctrl and ctrl.has_method("add_roof"):
			ctrl.call("add_roof", Transform3D(Basis(Vector3.UP, atan2(-hn.x, -hn.y)), Vector3(hq.x, Geo.LAKE_ICE_Y, hq.y)), 1.2, 1.2, 2.2)
	Props.vc_commit(st, v, 1.0, 300.0)
	Props.vc_commit(st2, v, 0.0, 260.0)
	var gm := Props.vc_commit(glow, v, 0.0, 320.0, false)
	gm.material_override = Toon.mat(Color("#ffd27a"), 0.0, 2.6)
	for sp: Vector3 in _spots:
		var spot := sp
		Interactable.make(v, spot + Vector3(0, 0.6, 0), 2.4,
			func(p: Node) -> String:
				var pl := p as Player
				if pl == null or pl.state != "walk" or pl.seat_vehicle or pl.carrying != "":
					return ""
				return "E: Ice fish (catch fish to sell)",
			func(p: Node) -> void:
				var pl := p as Player
				if pl:
					pl.start_fishing(spot))
	# a little wooden marker on the bank by each river hole, so it is found from the road
	var mk := Props.vc_begin()
	for sp: Vector3 in _river:
		Props.vc_box(mk, Vector3(0.12, 1.4, 0.12), Transform3D(Basis(), sp + Vector3(1.6, 0.7, 0.0)), Color("#6b4a32"))
		Props.vc_box(mk, Vector3(0.5, 0.32, 0.04), Transform3D(Basis(), sp + Vector3(1.6, 1.3, 0.0)), Color("#c8402f"))
	if not _river.is_empty():
		Props.vc_commit(mk, v, 0.0, 200.0)


## Map names: the ice-fishing huts and each river hole (what the old lake huts and Frosty Pond's holes had).
static func places() -> Array:
	_pick()
	var out: Array = []
	if not Geo.LAKE_HUTS.is_empty():
		var c := Vector2.ZERO
		for h: Vector2 in Geo.lake_holes():
			c += h
		c /= float(Geo.lake_holes().size())
		out.append(["Ice fishing", c, "fun"])
	for sp: Vector3 in _river:
		out.append(["River fishing", Vector2(sp.x, sp.z), "fun"])
	return out
