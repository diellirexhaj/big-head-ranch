class_name HuntZones
extends RefCounted
## Hunt seat: the hunting grounds (game, no predators) and the wild areas (predators), as round areas around
## a named spot. Nothing here holds a map position: every centre and sign is asked from the spots table
## (scripts/spots.gd). Until the map seat names them, TEST_SPOTS puts a small test ground and a small test
## wolf area near the ranch, measured from spots that exist today.
## You can always see where an area begins: a sign at the way in, a ring of pennant posts on its edge, and
## a small chip on the play screen while you are inside.

## kind "ground" = game only, never a predator; "wild" = predators live here. r = radius in metres when the
## map gives none. herd = what lives there (Defs.FULL_HERDS keys; counts per game day).
## With the new map on (MapPlan.on()) the areas are the map plan's wild polygons (data/map_plan.json):
## zone_at() answers MapPlan.wild_at(); the herd or pack lives in the largest circle around the polygon's middle
## that fits inside it (at most CORE_MAX m), the posts follow the polygon's edge, a sign stands at each of its
## sign spots. "herd" = the Defs.FULL_HERDS row when it is not the area's id.
const ZONES := {
	"whitetail_meadows": {"name": "Whitetail Meadows", "kind": "ground", "spot": "meadows_center", "sign": "meadows_sign", "r": 58.0},
	"wolf_ridge": {"name": "Wolf Ridge", "kind": "wild", "spot": "ridge_center", "sign": "ridge_sign", "r": 30.0},
	"bear_woods": {"name": "Bear Woods", "kind": "ground", "spot": "bear_woods_center", "sign": "bear_woods_sign", "r": 60.0},
	"hollowbrook": {"name": "Hollowbrook", "kind": "wild", "spot": "hollowbrook_center", "sign": "hollowbrook_sign", "r": 40.0, "herd": "hollowbrook_streets"},
}
const ORDER: Array[String] = ["whitetail_meadows", "wolf_ridge", "bear_woods", "hollowbrook"]
const CORE_MAX := 90.0

## [spot that exists today, offset from it]. Used only while the spots table does not know the id.
const TEST_SPOTS := {
	"meadows_center": ["gate", Vector3(-52.0, 0.0, -135.0)],
	"ridge_center": ["gate", Vector3(64.0, 0.0, -122.0)],
	"butcher_table": ["barn_site", Vector3(8.0, 0.0, -10.5)],
	"butcher_post": ["barn_site", Vector3(3.6, 0.0, -11.0)],
	"butcher_door": ["gate", Vector3(6.0, 0.0, 10.0)],
}

static var _ready_done := false
static var _centers: Dictionary = {}     # zone id -> Vector3 (on the ground)
## New map: zone id -> {poly: PackedVector2Array, c: Vector3, r: float, signs: [Vector2, ...]}.
static var _plan: Dictionary = {}


## The Defs.FULL_HERDS row of an area.
static func herd_key(id: String) -> String:
	return String(ZONES[id].get("herd", id)) if ZONES.has(id) else id


static func _plan_on() -> bool:
	return MapPlan.on()


## New map: read the wild polygons once.
static func _load_plan() -> void:
	if not _plan.is_empty():
		return
	for w: Variant in MapPlan.wild_areas():
		if not (w is Dictionary) or not ZONES.has(String((w as Dictionary).get("id", ""))):
			continue
		var poly := PackedVector2Array()
		for q: Variant in (w as Dictionary).get("poly", []):
			if q is Array and (q as Array).size() >= 2:
				poly.append(Vector2(float(q[0]), float(q[1])))
		if poly.size() < 3:
			continue
		var cen := Vector2.ZERO
		for q in poly:
			cen += q
		cen /= float(poly.size())
		var r := CORE_MAX
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			# (three quarters of the room: predators may still go a third of it past the circle and stay inside)
			r = minf(r, (Geometry2D.get_closest_point_to_segment(cen, a, b).distance_to(cen) - 6.0) * 0.75)
		var signs: Array = []
		for q: Variant in (w as Dictionary).get("signs", []):
			if q is Array and (q as Array).size() >= 2:
				signs.append(Vector2(float(q[0]), float(q[1])))
		_plan[String((w as Dictionary).id)] = {"poly": poly, "c": Vector3(cen.x, 0.0, cen.y), "r": maxf(20.0, r), "signs": signs}


## Fill in the test spots the map has not named yet. Safe to call often.
static func ensure_spots() -> void:
	if _ready_done:
		return
	_ready_done = true
	# the quick test world (--yard) also gets a test Bear Woods (deer, boar) and a test Hollowbrook (wild dogs),
	# well away from the ranch; the full world gets them only from the new map
	var spots := TEST_SPOTS.duplicate()
	if Settings.cl_yard:
		spots["bear_woods_center"] = ["gate", Vector3(-200.0, 0.0, 175.0)]
		spots["hollowbrook_center"] = ["gate", Vector3(80.0, 0.0, 160.0)]
	# the butcher table and post stand together by the barn, where nothing else answers E (a pen trough, the
	# storage door): the first of a few places round the barn that is clear of them
	if not Spots.has("butcher_table") and not Spots.has("butcher_post") and Spots.has("barn_site"):
		var barn := Spots.at("barn_site")
		var busy: Array = [MapBuilder.STORAGE_POS]
		for pen: String in MapBuilder.PENS:
			var r: Rect2 = MapBuilder.PENS[pen]
			busy.append(Vector3(r.position.x + 2.0, 0.0, r.position.y - 0.6))     # its trough (scenes/world/world.gd)
		var post_off := Vector3(-4.4, 0.0, -0.5)
		var pick := barn + Vector3(8.0, 0.0, -10.5)
		for off: Vector3 in [Vector3(8.0, 0.0, -10.5), Vector3(8.0, 0.0, -16.0), Vector3(2.0, 0.0, -16.0), Vector3(14.0, 0.0, -12.0), Vector3(-8.0, 0.0, -14.0), Vector3(14.0, 0.0, 6.0)]:
			var t := barn + off
			var clear := true
			for b: Vector3 in busy:
				if Vector2(t.x - b.x, t.z - b.z).length() < 6.0 or Vector2(t.x + post_off.x - b.x, t.z + post_off.z - b.z).length() < 6.0:
					clear = false
			if clear:
				pick = t
				break
		Spots.put("butcher_table", Vector3(pick.x, 0.0, pick.z))
		Spots.put("butcher_post", Vector3(pick.x + post_off.x, 0.0, pick.z + post_off.z))
	for id: String in spots:
		if not Spots.has(id):
			var row: Array = spots[id]
			if Spots.has(String(row[0])):
				var p: Vector3 = Spots.at(String(row[0])) + (row[1] as Vector3)
				Spots.put(id, Vector3(p.x, 0.0, p.z))
	_centers.clear()


static func has_zone(id: String) -> bool:
	if _plan_on():
		_load_plan()
		return _plan.has(id)
	return ZONES.has(id) and Spots.has(String(ZONES[id].spot))


static func center(id: String) -> Vector3:
	ensure_spots()
	if _centers.has(id):
		return _centers[id]
	if not has_zone(id):
		return Vector3.ZERO
	var p: Vector3 = (_plan[id].c as Vector3) if _plan_on() else Spots.at(String(ZONES[id].spot))
	p.y = MapBuilder.height(p.x, p.z)
	_centers[id] = p
	return p


static func radius(id: String) -> float:
	if _plan_on() and has_zone(id):
		return float(_plan[id].r)
	return float(ZONES[id].r) if ZONES.has(id) else 0.0


static func is_wild(id: String) -> bool:
	return ZONES.has(id) and String(ZONES[id].kind) == "wild"


static func label(id: String) -> String:
	return String(ZONES[id].name) if ZONES.has(id) else ""


## How far predators of this area go past its edge before they turn back (40 m; less in a small area).
static func over(id: String) -> float:
	return minf(HuntDefs.EDGE_OVER, radius(id) * 0.33)


## The area a spot lies in, "" outside every one. Cheap: two distance checks.
static func zone_at(pos: Vector3) -> String:
	if _plan_on():
		return MapPlan.wild_at(pos.x, pos.z)
	ensure_spots()
	for id: String in ORDER:
		if has_zone(id):
			var c := center(id)
			var r := radius(id)
			var dx := pos.x - c.x
			var dz := pos.z - c.z
			if dx * dx + dz * dz <= r * r:
				return id
	return ""


## Metres from the edge of an area (negative = inside).
static func edge_dist(id: String, pos: Vector3) -> float:
	var c := center(id)
	return Vector2(pos.x - c.x, pos.z - c.z).length() - radius(id)


## Pull a point back inside an area (margin metres from the edge; a negative margin lets it lie outside).
static func clamp_in(id: String, pos: Vector3, margin: float = 2.0) -> Vector3:
	var c := center(id)
	var d := Vector2(pos.x - c.x, pos.z - c.z)
	var lim := maxf(1.0, radius(id) - margin)
	if d.length() > lim:
		d = d.normalized() * lim
	return Vector3(c.x + d.x, 0.0, c.z + d.y)


## A safe place just outside an area: a few steps out from its sign nearest to `from`.
static func way_out(id: String, from: Vector3) -> Vector3:
	if _plan_on() and has_zone(id) and not (_plan[id].signs as Array).is_empty():
		var best: Vector2 = _plan[id].signs[0]
		for sg: Vector2 in _plan[id].signs:
			if sg.distance_to(Vector2(from.x, from.z)) < best.distance_to(Vector2(from.x, from.z)):
				best = sg
		var c := center(id)
		var out := (best - Vector2(c.x, c.z)).normalized()
		return Vector3(best.x + out.x * 4.0, 0.0, best.y + out.y * 4.0)
	var sp := sign_spot(id)
	return (sp[0] as Vector3) + HuntDefs.forward(float(sp[1])) * 4.0


## Where the sign of an area stands and which way it faces: the map's sign spot when there is one, else the
## point of the edge nearest to the ranch gate (the way most players come).
static func sign_spot(id: String) -> Array:
	var c := center(id)
	var from := Spots.at("gate")
	var sid := String(ZONES[id].sign)
	var p: Vector3
	if Spots.has(sid):
		p = Spots.at(sid)
	else:
		var d := Vector3(from.x - c.x, 0.0, from.z - c.z)
		d = d.normalized() if d.length() > 1.0 else Vector3(1, 0, 0)
		p = c + d * (radius(id) + 1.5)
	var out := Vector3(p.x - c.x, 0.0, p.z - c.z)
	out = out.normalized() if out.length() > 0.1 else Vector3(1, 0, 0)
	return [Vector3(p.x, MapBuilder.height(p.x, p.z), p.z), atan2(out.x, out.z)]


# ------------------------------------------------------------------ what you see in the world
## Signs and edge posts of every area. Built once per world on every PC; nothing here ever runs again.
static func build(root: Node3D) -> void:
	ensure_spots()
	var holder := Node3D.new()
	holder.name = "HuntZones"
	root.add_child(holder)
	var posts: Array = []
	for id: String in ORDER:
		if not has_zone(id):
			continue
		if _plan_on():
			_plan_marks(holder, id, posts)
			continue
		var c := center(id)
		var r := radius(id)
		_sign(holder, id)
		var n := maxi(12, int(round(TAU * r / 11.0)))
		for i in n:
			var a := TAU * float(i) / float(n)
			var x := c.x + sin(a) * r
			var z := c.z + cos(a) * r
			if MapBuilder.flat_dist(x, z) < 0.5 and _on_road(x, z):
				continue      # never a post on a road
			posts.append(Transform3D(Basis(Vector3.UP, a + PI * 0.5), Vector3(x, MapBuilder.height(x, z) - 0.03, z)))
	_post_ring(holder, posts)


## New map: may an animal stand here? Off every house lot (strict: also off roads, water and reserved ground,
## for the places they graze and rest). The old map and the yard: always.
static func free_at(x: float, z: float, strict: bool = false) -> bool:
	if not _plan_on():
		return true
	if strict:
		return MapPlan.free_ground(x, z, 1.5)
	return MapPlan.lot_at(x, z).is_empty()


## New map: the nearest free place to p inside the area (rings of 4 m out to `reach`), else p.
static func free_near(id: String, p: Vector3, reach: float = 40.0, strict: bool = true) -> Vector3:
	if free_at(p.x, p.z, strict):
		return p
	var c := center(id)
	var r := 4.0
	while r <= reach:
		for k in 12:
			var a := TAU * float(k) / 12.0
			var q := Vector3(p.x + sin(a) * r, 0.0, p.z + cos(a) * r)
			if Vector2(q.x - c.x, q.z - c.z).length() <= radius(id) + over(id) and free_at(q.x, q.z, strict):
				q.y = MapBuilder.height(q.x, q.z)
				return q
		r += 4.0
	return p


## New map: where the signs were put up ([area id, Vector2]) - for the checks.
static var signs_built: Array = []
const SIGN_ROAD_CLEAR := 2.5      # metres between a sign's middle and the road corridor (the board is 1.5 m wide)


## New map: a sign spot moved off the road corridor (the plan's spot can lie on the road): the nearest place
## at least SIGN_ROAD_CLEAR from it, looking first towards the area, then all round.
static func _off_road(p: Vector2, cen: Vector2) -> Vector2:
	if MapPlan.road_dist(p.x, p.y) >= SIGN_ROAD_CLEAR:
		return p
	var inward := (cen - p).normalized() if (cen - p).length() > 0.1 else Vector2(1, 0)
	for r in range(1, 13):
		for k in 12:
			var d := inward.rotated(TAU * float(k) / 12.0 * (1.0 if k % 2 == 0 else -1.0) * 0.5)
			var q := p + d * float(r)
			if MapPlan.road_dist(q.x, q.y) >= SIGN_ROAD_CLEAR and MapPlan.lot_at(q.x, q.y).is_empty():
				return q
	return p


## New map: a sign at each of the area's sign spots (facing out of the polygon), posts every 11 m along its edge.
static func _plan_marks(holder: Node3D, id: String, posts: Array) -> void:
	var pr: Dictionary = _plan[id]
	var poly: PackedVector2Array = pr.poly
	var cen := Vector2((pr.c as Vector3).x, (pr.c as Vector3).z)
	for sg0: Vector2 in pr.signs:
		var sg := _off_road(sg0, cen)
		var out := (sg - cen).normalized()
		_sign(holder, id, [Vector3(sg.x, MapBuilder.height(sg.x, sg.y), sg.y), atan2(out.x, out.y)])
		signs_built.append([id, sg])
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var n := maxi(1, int(a.distance_to(b) / 11.0))
		var ang := atan2(b.x - a.x, b.y - a.y)
		for k in n:
			var q := a.lerp(b, float(k) / float(n))
			if MapPlan.on_road(q.x, q.y, 2.0):
				continue
			posts.append(Transform3D(Basis(Vector3.UP, ang), Vector3(q.x, MapBuilder.height(q.x, q.y) - 0.03, q.y)))


static func _on_road(x: float, z: float) -> bool:
	if _plan_on():
		return MapPlan.on_road(x, z, 1.0)
	var p := Vector2(x, z)
	for sr: Array in MapBuilder.side_roads():
		var pts: Array = sr[0]
		for i in pts.size() - 1:
			if MapBuilder._seg_dist(p, pts[i], pts[i + 1]) < float(sr[1]) * 0.5 + 1.0:
				return true
	return false


## One draw for every edge post of every area.
static func _post_ring(holder: Node3D, xforms: Array) -> void:
	if xforms.is_empty():
		return
	var src := Props.load_model(HuntDefs.DIR + "edge_post.glb", 1.0, 0.4)
	if src == null:
		return
	var parts := Toon._all_meshes(src)
	for part in parts:
		var mi := part as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var rel := MapBuilder._rel_xform(mi, src)
		var mesh := mi.mesh.duplicate() as Mesh     # its own copy: the toon materials go onto the surfaces
		for s in mesh.get_surface_count():
			var mat := mi.get_surface_override_material(s)
			if mat:
				mesh.surface_set_material(s, mat)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xforms.size()
		for k in xforms.size():
			mm.set_instance_transform(k, (xforms[k] as Transform3D) * rel)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.name = "EdgePosts"
		mmi.visibility_range_end = 150.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mmi)
	src.free()


static func _sign(holder: Node3D, id: String, at: Array = []) -> void:
	var wild := is_wild(id)
	var sp := at if not at.is_empty() else sign_spot(id)
	var s := Props.load_model(HuntDefs.DIR + ("sign_paw.glb" if wild else "sign_antler.glb"), 1.0, 0.3)
	if s == null:
		s = Node3D.new()
	s.name = "Sign_" + id
	holder.add_child(s)
	s.position = sp[0]
	s.rotation.y = float(sp[1])
	if wild:
		var who := "wild dogs live here" if id == "hollowbrook" else "wolves live here"
		board_text(s, label(id).to_upper(), ("WILD AREA - %s\nA horn, a flare or a lit lantern\ndrives them off. In your truck\nthey keep away from you.") % who)
	elif id == "bear_woods":
		board_text(s, label(id).to_upper(), "HUNTING GROUND - deer\nMind the bear: a horn or a\nflare chases it off.\nKnife: hold E on the gold lines.")
	else:
		board_text(s, label(id).to_upper(), "HUNTING GROUND - deer\nNo predators here.\nWalk softly, mind the wind.\nKnife: hold E on the gold lines.")
	Props.set_vis_range(s, 120.0)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.5, 2.2, 0.16)
	cs.shape = box
	cs.position = Vector3(0.0, 1.1, -0.04)
	body.add_child(cs)
	s.add_child(body)


## The writing on a sign board of ours (board 1.5 x 1.0 m, its middle 1.6 m up, face at z +0.03): a title
## and a few short lines under it.
static func board_text(sign: Node3D, title: String, body: String) -> void:
	var font: Font = load("res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf")
	var t := Label3D.new()
	t.text = title
	t.font = font
	t.font_size = 52
	t.pixel_size = 0.0024
	t.outline_size = 0
	t.modulate = Color("#3a2414")
	t.position = Vector3(0.0, 1.93, 0.032)
	sign.add_child(t)
	var l := Label3D.new()
	l.text = body
	l.font = font
	l.font_size = 34
	l.pixel_size = 0.0024
	l.outline_size = 0
	l.line_spacing = -3.0
	l.modulate = Color("#3a2414")
	l.position = Vector3(0.0, 1.5, 0.032)
	sign.add_child(l)


# ------------------------------------------------------------------ rule checks
static func selftest() -> Array:
	var bad: Array = []
	ensure_spots()
	for id: String in ORDER:
		if not ZONES.has(id):
			bad.append("zones: %s is in ORDER but has no row" % id)
			continue
		if not has_zone(id):
			if id in ["whitetail_meadows", "wolf_ridge"]:
				bad.append("zones: %s has no centre spot" % id)
			continue
		if _plan_on():
			continue
		var c := center(id)
		if zone_at(c) != id or zone_at(c + Vector3(radius(id) + 5.0, 0, 0)) == id:
			bad.append("zones: %s must hold its centre and end at its edge" % id)
		if absf(edge_dist(id, c + Vector3(radius(id) + 7.0, 0, 0)) - 7.0) > 0.01:
			bad.append("zones: edge distance of %s" % id)
		var far := clamp_in(id, c + Vector3(500, 0, 0), 4.0)
		if absf(Vector2(far.x - c.x, far.z - c.z).length() - (radius(id) - 4.0)) > 0.01:
			bad.append("zones: clamp_in of %s" % id)
		if over(id) > HuntDefs.EDGE_OVER or over(id) <= 0.0:
			bad.append("zones: predators turn back at most 40 m past the edge")
		if not Defs.FULL_HERDS.has(herd_key(id)):
			bad.append("zones: %s has no herd row in Defs.FULL_HERDS" % id)
	# fair: no wild area touches the ranch, its gate or a town spot the game knows today
	for id: String in ORDER:
		if not is_wild(id) or not has_zone(id):
			continue
		for spot: String in ["gate", "cabin_door", "barn_site", "coop_site", "well", "diner_door", "market_ramp", "parking"]:
			if Spots.has(spot) and edge_dist(id, Spots.at(spot)) < over(id) + 10.0:
				bad.append("zones: the wild area %s (with the stretch predators may leave it) reaches '%s'" % [id, spot])
	if zone_at(Spots.at("gate")) != "" or zone_at(Spots.at("cabin_door")) != "":
		bad.append("zones: the ranch lies in no area")
	# the new map's areas (data/map_plan.json): every area is there, its herd lives inside its polygon
	var was := MapPlan.on()
	MapPlan.force(true)
	_plan.clear()
	for id: String in ORDER:
		if not has_zone(id):
			bad.append("zones (new map): %s is not in the map plan" % id)
			continue
		var pc: Vector3 = _plan[id].c
		var pr := float(_plan[id].r)
		if MapPlan.wild_at(pc.x, pc.z) != id or zone_at(pc) != id:
			bad.append("zones (new map): the middle of %s lies outside it" % id)
		for k in 8:
			var q := pc + Vector3(sin(TAU * k / 8.0), 0.0, cos(TAU * k / 8.0)) * (pr + over(id))
			if MapPlan.wild_at(q.x, q.z) != id:
				bad.append("zones (new map): the animals of %s could leave its polygon" % id)
				break
		if (_plan[id].signs as Array).is_empty():
			bad.append("zones (new map): %s has no sign spot" % id)
	MapPlan.force(was)
	_plan.clear()
	_centers.clear()
	if zone_at(Vector3(99999, 0, 99999)) != "":
		bad.append("zones: far away is no area")
	return bad
