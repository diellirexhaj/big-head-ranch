extends RefCounted
## The audit of the NEW map as the game builds it (`-- --newmap --shot mapaudit`, tools/map_audit.gd hands over).
## It judges what the map builders made from data/map_plan.json, with one summary line per district:
##   plan roads   dead ends, islands, bad junctions, roads to nothing (the plan itself, tools/map_audit.gd)
##   road         every 8 m of every road, centre and both lanes: a ray from above must meet the road deck of
##                PlanRoads / PlanJunctions at the plan's height (missing / off grade / covered by something)
##   ground       the ground meshes of PlanGround must never come up through a carriageway
##   things       what stands on a road, floats above or is sunk into the ground (tools/map_audit.gd, against the
##                plan's surface - the ground colliders exist only near players -, with merged
##                meshes split into their separate pieces so every house and fence of a batch is judged)
##   doors        every building of PlanLots: its door looks at its street and the way from the door to the street
##                is free (nothing solid in front of it, the door not inside something solid)
## The lead merges a map builder's work only when its districts read "findings 0". Things of the places that are
## not re-housed yet (still at today's numbers) are counted on one line of their own, not in the districts.
## Test tool only.
## Run it with a window (MultiMesh instances - trees, posts - cannot be read without a renderer):
##   bash /e/rg-wt/gslot.sh <seat> "$G" --path . -- --host --port PORT --new --nosave --newmap --shot mapaudit
##        --low --window 0,0,960,540 --quit-after-sec 300 < /dev/null
## Prints `[mapaudit] <district> | ...` lines, `[mapaudit] NEW MAP: n findings ... VERDICT PASS|FAIL` and writes
## shots/full/map_audit_new.json (every finding with its position, for tools/map_audit_new_draw.py).

const A := preload("res://tools/map_audit.gd")
const ROAD_PARTS := ["PlanRoads", "PlanJunctions"]
## Parts that are the ground or the road themselves (they lie on the road by design) or are judged elsewhere.
const NOT_THINGS := ["PlanGround", "PlanRoads", "PlanJunctions", "PlanWater", "PlanYard", "Sky", "WorldEnvironment"]
const ROAD_STEP := 8.0         # metres between road samples
const GRADE_TOL := 0.15        # the deck may differ this much from the plan's height
const COVER_TOL := 0.05        # anything solid higher than this above the deck covers the road
const DOOR_ANGLE := 75.0       # a door may look this far (degrees) away from the way to its street
const DOOR_REACH := 45.0       # a door further than this from any road has no street
const NO_DOOR := ["park", "car park"]
## Builders of the new map that are not a Plan* part but stand where MapPlan put them (anchors, features, spots):
## judged per district like the plan parts. Places still at today's numbers stay in the "not judged" line.
const NEW_MAP_MAKERS := ["PlaceSigns", "Hollowbrook", "StarfallHouse", "Northwind", "HuntZones", "PlaneCtl", "PlaneLesson",
	"CinemaHall", "HollowNoteMouth"]
const LIST_MAX := 300          # finding lines printed per check
## --- rh1 seat --- re-housed places whose own node is not called Plan...: maker -> place id ("" = the plaza)
const REHOUSED_MAKERS := {"CasinoHall": "casino", "ArcadeHall": "arcade", "SnowcapSavings": "bank_hq", "TuningGarage": "tuning",
	"TuningBay": "tuning", "RanchGoodsStall": "", "MoneyDesk": "bank_hq", "CinemaHall": "cinema"}

static var _findings: Array = []
static var _dist: Dictionary = {}
static var _bays: Dictionary = {}   # Vector2i (8 m cell) -> [[x, z, yaw degrees]] of the kerb parking bays


## Builds the lookup of the plan's kerb parking bays (on the carriageway's edge, 2.5 m wide, 6 m long).
static func _bay_index() -> void:
	_bays.clear()
	for b: Dictionary in MapPlan.parking_bays():
		if String(b.get("kind", "")) != "kerb":
			continue
		var x := float(b["x"])
		var z := float(b["z"])
		for ix in range(floori((x - 4.0) / 8.0), floori((x + 4.0) / 8.0) + 1):
			for iz in range(floori((z - 4.0) / 8.0), floori((z + 4.0) / 8.0) + 1):
				var k := Vector2i(ix, iz)
				if not _bays.has(k):
					_bays[k] = []
				(_bays[k] as Array).append([x, z, float(b.get("yaw", 0.0))])


## True when (x, z) lies in a marked kerb bay strip (`grow` widens it across, towards the lane).
static func _in_bay(x: float, z: float, grow: float = 0.0) -> bool:
	for row: Array in _bays.get(Vector2i(floori(x / 8.0), floori(z / 8.0)), []):
		var yaw := deg_to_rad(float(row[2]))
		var along := Vector2(sin(yaw), cos(yaw))
		var d := Vector2(x - float(row[0]), z - float(row[1]))
		if absf(d.dot(along)) <= 3.2 and absf(d.dot(Vector2(-along.y, along.x))) <= 1.25 + grow:
			return true
	return false


static func run(main: Node, p: Node3D) -> void:
	var tree := main.get_tree()
	var world := main.get("world") as Node3D
	await tree.create_timer(8.0).timeout   # the ground's near tiles and the lots' batches settle
	main.get_node("/root/Game").set("minutes", 13.0 * 60.0)
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	var res := audit(world)
	var fa := FileAccess.open("res://shots/full/map_audit_new.json", FileAccess.WRITE)
	fa.store_string(JSON.stringify(A._plain(res)))
	fa.close()
	print("[mapaudit] wrote shots/full/map_audit_new.json")
	if DisplayServer.get_name() != "headless":
		await _pictures(main, world, p, res)
	print("[mapaudit] DONE")
	await tree.create_timer(0.3).timeout
	tree.quit()


## Judges the built new map under `world`. Returns {districts: {id: counts}, findings: [...], total, parts, seconds}.
static func audit(world: Node3D) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	_findings = []
	_dist = {}
	_bay_index()
	for ds: Dictionary in MapPlan.districts():
		_row(String(ds["id"]))
	_row("country")
	var parts: Array = []
	for c in world.get_children():
		if String(c.name).begins_with("Plan"):
			parts.append(String(c.name))
	var space := world.get_world_3d().direct_space_state
	# ------------------------------------------------------------ plan roads
	var places: Array = []
	for pl: Dictionary in MapPlan.places():
		places.append(Vector2(float(pl["x"]), float(pl["z"])))
	var rf := A.road_findings(A.plan_roads(), places)
	for key: String in ["dead_ends", "islands", "bad_junctions", "ends_at_nothing"]:
		for f: Dictionary in rf[key]:
			var q: Vector2 = f["pos"]
			_add("plan_roads", Vector3(q.x, 0.0, q.y), "%s: %s (%s)" % [key, String(f["what"]), String(f["road"])], "plan")
	var t1 := Time.get_ticks_msec()
	# ------------------------------------------------------------ road decks (package C) and what covers them
	if parts.has("PlanRoads"):
		_roads(world, space)
	var t2 := Time.get_ticks_msec()
	# ------------------------------------------------------------ ground through the road (package B)
	var gv := 0
	var gn := world.get_node_or_null("PlanGround")
	if gn != null:
		gv = _ground(gn)
	var t3 := Time.get_ticks_msec()
	# ------------------------------------------------------------ things on roads, floating, sunk (B forest, C signs, D lots, places)
	var skip: Array = A.SKIP_TOP.duplicate()
	skip.append_array(NOT_THINGS)
	var hf := func(x: float, z: float) -> float: return MapPlan.surface_height(x, z)
	var sf := A.scene_findings(world, A.plan_roads(), hf, {"skip_top": skip, "limit": 1.0e9, "bounds": MapPlan.bounds(), "split": true, "rays": false})
	var others: Array = []   # things of places not re-housed yet (still at today's numbers): listed apart, not judged per district
	for key: String in ["on_road", "floating", "sunk"]:
		for f: Dictionary in sf[key]:
			var owner := String(f.get("owner", "?"))
			if key == "on_road" and owner.begins_with("PlanTraffic") and _in_bay((f["pos"] as Vector3).x, (f["pos"] as Vector3).z, 0.4):
				continue   # a parked car in its marked kerb bay (one that reaches into the driving lane stays a finding)
			if key == "on_road" and _in_group(world, String(f.get("path", "")), "road_gate"):
				continue   # a gate that closes a road on purpose (Hollowbrook's chain, the lane to Starfall House)
			if key == "floating" and (_in_group(world, String(f.get("path", "")), "fx_float") or String(f.get("path", "")).contains("SearchGlints")):
				continue   # effects that float on purpose (search glints, sparkles)
			var rh: Variant = REHOUSED_MAKERS.get(owner.get_slice("/", 0))   # --- rh1 seat --- re-housed: judged in its district
			var pal := owner.get_slice("/", 0).trim_prefix("Pallet_") if owner.begins_with("Pallet_") else ""   # --- rh1 seat --- a re-housed shop's pallet
			if owner.begins_with("Plan") or NEW_MAP_MAKERS.has(owner.get_slice("/", 0)) or (rh != null and (String(rh) == "" or MapPlan.rehoused(String(rh)))) or (pal != "" and MapPlan.rehoused(pal)):
				_add(key, f["pos"], String(f["what"]), owner)
			else:
				f["check"] = key
				others.append(f)
	var t4 := Time.get_ticks_msec()
	# ------------------------------------------------------------ doors (package D)
	var doors := 0
	if parts.has("PlanLots") and ResourceLoader.exists("res://scripts/mapplan/plan_lots.gd"):
		doors = _doors(space)
	var t5 := Time.get_ticks_msec()
	# ------------------------------------------------------------ lots planned / filled (information, not findings)
	var filled: Dictionary = {}
	if parts.has("PlanLots") and ResourceLoader.exists("res://scripts/mapplan/plan_lots.gd"):
		filled = (load("res://scripts/mapplan/plan_lots.gd") as GDScript).call("all_info")
	for l: Dictionary in MapPlan.lots():
		if String(l["kind"]) == "pad" or String(l.get("use", "")).begins_with("place:"):
			continue
		var r := _row(_district(float(l["x"]), float(l["z"])))
		r["lots"] = int(r["lots"]) + 1
		if filled.has(String(l["id"])):
			r["lots_built"] = int(r["lots_built"]) + 1
	# ------------------------------------------------------------ report
	var total := 0
	var bad_d := 0
	var ids: Array = _dist.keys()
	ids.sort()
	for id: String in ids:
		var r: Dictionary = _dist[id]
		var n := int(r["plan_roads"]) + int(r["road_missing"]) + int(r["road_grade"]) + int(r["road_covered"]) + int(r["ground_over_road"]) + int(r["on_road"]) + int(r["floating"]) + int(r["sunk"]) + int(r["door_away"]) + int(r["door_blocked"])
		r["findings"] = n
		total += n
		if n > 0:
			bad_d += 1
		if int(r["road_samples"]) + int(r["lots"]) + n == 0:
			continue
		print("[mapaudit] %-10s | plan roads %d | road %d samples: missing %d, off grade %d, covered %d | ground over road %d | on road %d | floating %d | sunk %d | doors %d: facing away %d, blocked %d | lots %d/%d built | findings %d" % [
			id, int(r["plan_roads"]), int(r["road_samples"]), int(r["road_missing"]), int(r["road_grade"]), int(r["road_covered"]), int(r["ground_over_road"]),
			int(r["on_road"]), int(r["floating"]), int(r["sunk"]), int(r["doors"]), int(r["door_away"]), int(r["door_blocked"]), int(r["lots_built"]), int(r["lots"]), n])
	var by_check: Dictionary = {}
	for f: Dictionary in _findings:
		by_check[String(f["check"])] = int(by_check.get(String(f["check"]), 0)) + 1
	for key: String in by_check:
		var shown := 0
		for f: Dictionary in _findings:
			if String(f["check"]) != key:
				continue
			if shown < LIST_MAX:
				var q: Vector3 = f["pos"]
				print("[mapaudit]   %s %s @ (%d, %d, %d) [%s] %s" % [String(f["district"]), key, int(q.x), int(q.y), int(q.z), String(f["owner"]), String(f["what"])])
			shown += 1
		if shown > LIST_MAX:
			print("[mapaudit]   ... %d more %s" % [shown - LIST_MAX, key])
	for key: String in ["on_road", "floating", "sunk"]:
		if not (sf[key] as Array).is_empty():
			print("[mapaudit] %s by maker: %s" % [key, str(A.by_owner(sf[key]).slice(0, 20))])
	print("[mapaudit] not judged per district: %d findings of places that still stand at today's numbers (not re-housed yet), by maker: %s" % [
		others.size(), str(A.by_owner(others, true).slice(0, 25))])
	var per_maker: Dictionary = {}
	for f: Dictionary in others:   # a few of each maker, with where they are, for the re-housing helpers
		var mk := String(f.get("owner", "?")).get_slice("/", 0)
		per_maker[mk] = int(per_maker.get(mk, 0)) + 1
		if int(per_maker[mk]) <= 4:
			var q: Vector3 = f["pos"]
			print("[mapaudit]   not re-housed %s @ (%d, %d, %d) [%s] %s" % [String(f["check"]), int(q.x), int(q.y), int(q.z), String(f.get("owner", "?")), String(f["what"])])
	# one line per builder: what each map builder and each new-map place has left to fix
	var per_b: Dictionary = {}
	for f: Dictionary in _findings:
		var b := String(f["owner"]).get_slice("/", 0)
		if not per_b.has(b):
			per_b[b] = {}
		per_b[b][String(f["check"])] = int((per_b[b] as Dictionary).get(String(f["check"]), 0)) + 1
	var bnames: Array = per_b.keys()
	bnames.sort()
	for b: String in bnames:
		print("[mapaudit] builder %-16s %s" % [b, str(per_b[b])])
	var secs := float(Time.get_ticks_msec() - t0) / 1000.0
	print("[mapaudit] timing: plan roads %.1f s, road decks %.1f s, ground %.1f s (%d vertices), things %.1f s (%d judged, %d MultiMesh instances not read), doors %.1f s (%d)" % [
		float(t1 - t0) / 1000.0, float(t2 - t1) / 1000.0, float(t3 - t2) / 1000.0, gv, float(t4 - t3) / 1000.0, int(A.last_stats.get("judged", 0)), int(A.last_stats.get("multimesh_not_read", 0)), float(t5 - t4) / 1000.0, doors])
	var missing_parts: Array = []
	for nm: String in ["PlanGround", "PlanRoads", "PlanJunctions", "PlanLots"]:
		if not parts.has(nm):
			missing_parts.append(nm)
	print("[mapaudit] NEW MAP: %d findings in %d districts | parts built: %s%s | %.1f s | VERDICT %s" % [total, bad_d, ", ".join(parts),
		(" | NOT BUILT (not judged): " + ", ".join(missing_parts)) if not missing_parts.is_empty() else "", secs, "PASS" if total == 0 else "FAIL"])
	return {"districts": _dist, "findings": _findings, "total": total, "parts": parts, "seconds": secs, "by_check": by_check, "others": others.size(),
		"others_list": others.map(func(f: Dictionary) -> Dictionary: return {"check": f["check"], "pos": f["pos"], "what": f["what"], "owner": f.get("owner", "?")})}


## True when the node at `path` or one of its parents is in `group`.
static func _in_group(world: Node, path: String, group: String) -> bool:
	if path == "":
		return false
	var n: Node = world.get_node_or_null(NodePath(path))
	while n != null and n != world:
		if n.is_in_group(group):
			return true
		n = n.get_parent()
	return false


static func _row(id: String) -> Dictionary:
	if not _dist.has(id):
		_dist[id] = {"plan_roads": 0, "road_samples": 0, "road_missing": 0, "road_grade": 0, "road_covered": 0, "ground_over_road": 0,
			"on_road": 0, "floating": 0, "sunk": 0, "doors": 0, "door_away": 0, "door_blocked": 0, "lots": 0, "lots_built": 0, "findings": 0}
	return _dist[id]


static func _district(x: float, z: float) -> String:
	var d := MapPlan.district_at(x, z)
	return d if d != "" else "country"


static func _add(check: String, pos: Vector3, what: String, owner: String) -> void:
	var d := _district(pos.x, pos.z)
	var r := _row(d)
	r[check] = int(r[check]) + 1
	_findings.append({"check": check, "district": d, "pos": pos, "what": what, "owner": owner})


## The child of `world` a node belongs to ("PlanRoads", "PlanLots", "Players", ...).
static func _top(n: Node, world: Node) -> String:
	while n != null and n.get_parent() != world:
		n = n.get_parent()
	return String(n.name) if n != null else ""


## First solid thing straight down through (x, z) from y0 to y1, skipping moving bodies (cars, players, animals).
static func _ray(space: PhysicsDirectSpaceState3D, x: float, z: float, y0: float, y1: float, exclude: Array = []) -> Dictionary:
	var ex: Array[RID] = []
	for r: RID in exclude:
		ex.append(r)
	for i in 6:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, y0, z), Vector3(x, y1, z), 0xFFFFFFFF, ex)
		q.collide_with_areas = false
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty():
			return {}
		var c: Object = hit["collider"]
		if c is RigidBody3D or c is CharacterBody3D or c is AnimatableBody3D:
			ex.append(hit["rid"])
			continue
		return hit
	return {}


# ============================================================================================ road decks
static func _roads(world: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	for e: Dictionary in MapPlan.edges():
		var c := MapPlan.road_class(String(e["cls"]))
		var half := float(c.get("w", 8.0)) * 0.5
		var pts: Array = e["pts"]
		var carry := 0.0
		var cells: Dictionary = {}   # one finding per 24 m of road and kind
		for i in pts.size() - 1:
			var a := Vector2(float(pts[i][0]), float(pts[i][1]))
			var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
			var seg := a.distance_to(b)
			if seg < 0.01:
				continue
			var dir := (b - a) / seg
			var side := Vector2(-dir.y, dir.x)
			var s := carry
			while s < seg:
				var m := a + dir * s
				for off: float in [0.0, -(half - 0.7), half - 0.7]:
					var q := m + side * off
					_road_sample(world, space, q.x, q.y, String(e.get("name", "road")), cells)
				s += ROAD_STEP
			carry = s - seg


static func _road_sample(world: Node3D, space: PhysicsDirectSpaceState3D, x: float, z: float, road: String, cells: Dictionary) -> void:
	if not MapPlan.on_road(x, z, -0.2):
		return   # the lateral sample of a bend or a narrow joint lies off the carriageway: not judged
	if _in_bay(x, z, 0.3):
		return   # a marked parking bay: a parked car may stand on it
	for rb: Dictionary in MapPlan.roundabouts():
		if Vector2(x - float(rb["x"]), z - float(rb["z"])).length() < float(MapPlan.data().get("roundabout_r", 15.0)):
			return   # a roundabout (its island, its ring) is the road builder's own shape: judged by its tour
	var want := MapPlan.surface_height(x, z)
	var r := _row(_district(x, z))
	r["road_samples"] = int(r["road_samples"]) + 1
	var hit := _ray(space, x, z, want + 30.0, want - 30.0)
	var ck := "%s_%d_%d" % [road, floori(x / 24.0), floori(z / 24.0)]
	if hit.is_empty():
		_once(cells, ck + "m", "road_missing", Vector3(x, want, z), "no road deck on %s (nothing solid under this point)" % road, "PlanRoads")
		return
	var top := _top(hit["collider"] as Node, world)
	var y := (hit["position"] as Vector3).y
	if ROAD_PARTS.has(top):
		if absf(y - want) > GRADE_TOL:
			_once(cells, ck + "g", "road_grade", Vector3(x, y, z), "the deck of %s is %.2f m %s the plan's height" % [road, absf(y - want), "above" if y > want else "below"], top)
		return
	if y > want + COVER_TOL:
		var what := "the ground" if top == "PlanGround" else "'%s'" % A._clean(String((hit["collider"] as Node).name))
		_once(cells, ck + "c", "road_covered", Vector3(x, y, z), "%s covers %s, %.2f m above the deck" % [what, road, y - want], top)
		# is the deck there under it?
		var under := _ray(space, x, z, y - 0.02, want - 30.0, [hit["rid"]])
		if not under.is_empty() and ROAD_PARTS.has(_top(under["collider"] as Node, world)):
			return
	_once(cells, ck + "m", "road_missing", Vector3(x, want, z), "no road deck on %s (only %s under this point)" % [road, top], "PlanRoads")


static func _once(cells: Dictionary, key: String, check: String, pos: Vector3, what: String, owner: String) -> void:
	if cells.has(key):
		return   # one finding per 24 m of a road and per kind
	cells[key] = true
	_add(check, pos, what, owner)


# ============================================================================================ ground through roads
## Counts the ground vertices that stand above a carriageway (more than 3 cm over the deck, 30 cm inside its edge).
static func _ground(gn: Node) -> int:
	var count := 0
	var cells: Dictionary = {}
	var stack: Array = [gn]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and not (n as Node3D).is_visible_in_tree():
			continue
		for c in n.get_children():
			stack.append(c)
		if not (n is MeshInstance3D) or (n as MeshInstance3D).mesh == null:
			continue
		var mi := n as MeshInstance3D
		var xf := mi.global_transform
		for s in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(s)
			if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
				continue
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			count += v.size()
			for q in v:
				var w := xf * q
				if not MapPlan.on_road(w.x, w.z, -0.3):
					continue
				var deck := MapPlan.surface_height(w.x, w.z)
				if w.y > deck + 0.03:
					var ck := Vector2i(floori(w.x / 16.0), floori(w.z / 16.0))
					if not cells.has(ck):
						cells[ck] = true
						var nr := MapPlan.nearest_road(w.x, w.z)
						_add("ground_over_road", Vector3(w.x, w.y, w.z), "the ground mesh '%s' comes %.2f m up through %s" % [A._clean(String(mi.name)), w.y - deck, String(nr.get("name", "a road"))], "PlanGround")
	return count


# ============================================================================================ doors
static func _doors(space: PhysicsDirectSpaceState3D) -> int:
	var all: Dictionary = (load("res://scripts/mapplan/plan_lots.gd") as GDScript).call("all_info")
	var n := 0
	for id: String in all:
		var row: Dictionary = all[id]
		if NO_DOOR.has(String(row.get("family", ""))) or not row.has("door"):
			continue
		var door: Vector3 = row["door"]
		n += 1
		var r := _row(_district(door.x, door.z))
		r["doors"] = int(r["doors"]) + 1
		var yaw := float(row.get("yaw", 0.0))   # PlanLots writes the yaw in radians (Site.yaw = atan2 of its +Z)
		var face := Vector2(sin(yaw), cos(yaw))
		var nr := MapPlan.nearest_road(door.x, door.z)
		var label := "%s %s (%s)" % [String(row.get("family", "building")), id, String(row.get("address", ""))]
		if nr.is_empty() or float(nr["dist"]) - float(nr["half"]) > DOOR_REACH:
			_add("door_away", door, "%s: no street within %d m of its door" % [label, int(DOOR_REACH)], "PlanLots")
			continue
		var rp: Vector3 = nr["point"]
		var to := Vector2(rp.x - door.x, rp.z - door.z)
		var ang := rad_to_deg(face.angle_to(to.normalized())) if to.length() > 0.5 else 0.0
		if absf(ang) > DOOR_ANGLE:
			_add("door_away", door, "%s: its door looks %d degrees away from %s" % [label, int(absf(ang)), String(nr.get("name", "its street"))], "PlanLots")
		# the door is not inside something solid, and the first 4 m out of it are free (at knee and head height)
		var pq := PhysicsPointQueryParameters3D.new()
		pq.position = door + Vector3(0, 1.0, 0)
		pq.collide_with_areas = false
		var inside := space.intersect_point(pq, 4)
		var stuck := ""
		for h: Dictionary in inside:
			var c: Object = h["collider"]
			if not (c is RigidBody3D or c is CharacterBody3D) and String((c as Node).get_meta("surface", "")) == "":
				stuck = A._clean(String((c as Node).name))
		if stuck == "":
			var out3 := Vector3(face.x, 0.0, face.y)
			for hgt: float in [0.5, 1.6]:
				var from := door + Vector3(0, hgt, 0) + out3 * 0.2
				var q := PhysicsRayQueryParameters3D.create(from, from + out3 * 4.0)
				q.collide_with_areas = false
				var hit: Dictionary = space.intersect_ray(q)
				if not hit.is_empty():
					var c: Object = hit["collider"]
					if not (c is RigidBody3D or c is CharacterBody3D) and String((c as Node).get_meta("surface", "")) == "":
						stuck = "'%s' %.1f m in front of it" % [A._clean(String((c as Node).name)), (hit["position"] as Vector3).distance_to(from)]
						break
		else:
			stuck = "inside '%s'" % stuck
		if stuck != "":
			_add("door_blocked", door, "%s: the way out of its door is blocked: %s" % [label, stuck], "PlanLots")
	return n


# ============================================================================================ pictures
## Up to 8 pictures of the worst findings, as a driver or walker sees them: shots/full/map_new_bad_<n>_<check>.png
static func _pictures(main: Node, world: Node3D, p: Node3D, res: Dictionary) -> void:
	var tree := main.get_tree()
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 900.0
	world.add_child(cam)
	if main.has_method("_attach_fx"):
		main.call("_attach_fx", cam)
	cam.current = true
	var picks: Array = []
	for f: Dictionary in res["findings"]:
		if String(f["check"]) == "plan_roads":
			continue
		var far := true
		for g: Dictionary in picks:
			if (g["pos"] as Vector3).distance_to(f["pos"]) < 60.0:
				far = false
		if far:
			picks.append(f)
		if picks.size() >= 8:
			break
	var idx := 0
	for f: Dictionary in picks:
		var pos: Vector3 = f["pos"]
		var nr := MapPlan.nearest_road(pos.x, pos.z)
		var d2 := Vector2(1, 0)
		if not nr.is_empty():
			var rd: Vector3 = nr["dir"]
			d2 = Vector2(rd.x, rd.z).normalized()
		var from := Vector3(pos.x - d2.x * 14.0, 0.0, pos.z - d2.y * 14.0)
		from.y = maxf(MapPlan.surface_height(from.x, from.z), pos.y) + 3.5
		p.global_position = from + Vector3(0, 60, 0)
		await tree.create_timer(1.2).timeout
		cam.global_position = from
		cam.look_at(Vector3(pos.x, pos.y + 0.8, pos.z), Vector3.UP)
		await tree.create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		main.get_viewport().get_texture().get_image().save_png("res://shots/full/map_new_bad_%d_%s.png" % [idx, String(f["check"])])
		print("[mapaudit] picture %d (%s) @ (%d, %d): %s" % [idx, String(f["check"]), int(pos.x), int(pos.z), String(f["what"])])
		idx += 1
	cam.queue_free()
