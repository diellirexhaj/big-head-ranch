extends RefCounted
## Map audit (`--shot mapaudit`, or call the static functions on any road list + built scene).
## Finds what the owner saw after the first playtest, as numbers:
##   road_findings()  - dead ends, road pieces not joined to the network, badly shaped junctions, roads to nowhere
##   scene_findings() - things standing on / hanging low over a road, things floating above or sunk into the ground
## The new map must pass both with zero findings. Test tool only: nothing here runs in the game.
## Load with: var A: GDScript = load("res://tools/map_audit.gd")

const SKIP_TOP := ["Players", "Vehicles", "Animals", "Traffic", "Townsfolk", "Plots", "Builds", "Heist", "Sprint", "FishHoles", "RoadSnowBanks", "Wildlife"]
const CELL := 8.0            # road lookup grid
const ROAD_MARGIN := 0.3     # a thing may lean this far over the road edge
const RISE_MIN := 0.25       # lower than this above the road surface = paint, kerbs, manholes
const OVERHEAD := 4.5        # starting higher than this above the road = festoons, arches, signs over the road
const LOW_BLOCK := 2.0       # starting lower than this = it blocks the lane; higher = it hangs low over it
const FLOAT_GAP := 0.35      # bottom this far above whatever is under it = floating
const FLOAT_MAX := 3.5       # higher than this and not held by anything: wall-mounted / hanging, not judged
const SLOPE_HANG := 1.2      # one side of a standing thing this far above the slope = hanging over it
const MIN_ANGLE := 50.0      # junction arms closer than this (degrees)
const JOIN_EXT := 6.0        # a road end this far from another road's edge still counts as joined (as traffic does)
const CLOSE_JUNCTIONS := 12.0
const NOTHING_R := 25.0

## Filled by scene_findings(): footprints of the bigger things it saw ([x, z, w, d, h]), for the pictures.
static var last_buildings: Array = []
static var last_stats: Dictionary = {}
static var _mesh_cache: Dictionary = {}
static var _shape_cache: Dictionary = {}
static var _h_cache: Dictionary = {}
static var _hr := -1
static var _mm_unread := 0
static var _hdir := Vector2.ZERO
static var _parts_cache: Dictionary = {}


# ============================================================================================ roads
static func _norm(roads_in: Array) -> Array:
	var out: Array = []
	for r: Dictionary in roads_in:
		var pts := PackedVector2Array()
		for q: Variant in r.get("pts", []):
			pts.append(q as Vector2)
		if pts.size() < 2:
			continue
		var closed := bool(r.get("closed", false))
		var cum := PackedFloat32Array()
		var total := 0.0
		var lo := pts[0]
		var hi := pts[0]
		for i in pts.size():
			cum.append(total)
			lo = Vector2(minf(lo.x, pts[i].x), minf(lo.y, pts[i].y))
			hi = Vector2(maxf(hi.x, pts[i].x), maxf(hi.y, pts[i].y))
			if i < pts.size() - 1:
				total += pts[i].distance_to(pts[i + 1])
			elif closed:
				total += pts[i].distance_to(pts[0])
		var w := float(r.get("width", 8.0))
		var turning: Variant = r.get("turning", false)
		var t0 := false
		var t1 := false
		if turning is Array and (turning as Array).size() >= 2:
			t0 = bool((turning as Array)[0])
			t1 = bool((turning as Array)[1])
		elif turning is bool:
			t0 = bool(turning)
			t1 = bool(turning)
		out.append({"name": String(r.get("name", "road %d" % out.size())), "pts": pts, "width": w, "closed": closed,
			"kind": String(r.get("kind", "asphalt")), "cum": cum, "total": total, "rect": Rect2(lo, hi - lo).grow(w), "t0": t0, "t1": t1})
	return out


static func _find(parent: Array, i: int) -> int:
	while int(parent[i]) != i:
		parent[i] = parent[int(parent[i])]
		i = int(parent[i])
	return i


static func _union(parent: Array, a: int, b: int) -> void:
	var ra := _find(parent, a)
	var rb := _find(parent, b)
	if ra != rb:
		parent[ra] = rb


static func _acute(a: Vector2, b: Vector2) -> float:
	var d := absf(a.normalized().dot(b.normalized()))
	return rad_to_deg(acos(clampf(d, 0.0, 1.0)))


## Nearest point of a road's centre line to p: [distance, point, metres along, direction there].
static func _nearest_on(r: Dictionary, p: Vector2) -> Array:
	var pts: PackedVector2Array = r.pts
	var cum: PackedFloat32Array = r.cum
	var n := pts.size()
	var segs := n if bool(r.closed) else n - 1
	var best := INF
	var bq := Vector2.ZERO
	var along := 0.0
	var bdir := Vector2.RIGHT
	for i in segs:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var q := a + ab * t
		var d := q.distance_to(p)
		if d < best:
			best = d
			bq = q
			along = cum[i] + ab.length() * t
			bdir = ab.normalized()
	return [best, bq, along, bdir]


static func _cross(roads: Array, i: int, j: int, marks: Array, bad: Array, parent: Array) -> void:
	var ra: Dictionary = roads[i]
	var rb: Dictionary = roads[j]
	var pa: PackedVector2Array = ra.pts
	var pb: PackedVector2Array = rb.pts
	var ca: PackedFloat32Array = ra.cum
	var cb: PackedFloat32Array = rb.cum
	var na := pa.size()
	var nb := pb.size()
	var sa := na if bool(ra.closed) else na - 1
	var sb := nb if bool(rb.closed) else nb - 1
	for x in sa:
		var a0 := pa[x]
		var a1 := pa[(x + 1) % na]
		var r := a1 - a0
		var box := Rect2(Vector2(minf(a0.x, a1.x), minf(a0.y, a1.y)), (a1 - a0).abs()).grow(0.5)
		for y in sb:
			var b0 := pb[y]
			var b1 := pb[(y + 1) % nb]
			if maxf(b0.x, b1.x) < box.position.x or minf(b0.x, b1.x) > box.end.x or maxf(b0.y, b1.y) < box.position.y or minf(b0.y, b1.y) > box.end.y:
				continue
			var s := b1 - b0
			var rxs := r.cross(s)
			if absf(rxs) < 0.0001:
				continue
			var qp := b0 - a0
			var t := qp.cross(s) / rxs
			var u := qp.cross(r) / rxs
			if t < 0.0 or t > 1.0 or u < 0.0 or u > 1.0:
				continue
			var hit := a0 + r * t
			var end_a := not bool(ra.closed) and (hit.distance_to(pa[0]) < 1.5 or hit.distance_to(pa[na - 1]) < 1.5)
			var end_b := not bool(rb.closed) and (hit.distance_to(pb[0]) < 1.5 or hit.distance_to(pb[nb - 1]) < 1.5)
			if end_a and end_b:
				continue   # two roads meeting end to end: a bend, looked at with the road ends
			var dup := false
			for m: Array in marks[i]:
				if int(m[2]) == j and (m[1] as Vector2).distance_to(hit) < 1.0:
					dup = true
					break
			if dup:
				continue
			(marks[i] as Array).append([ca[x] + t * r.length(), hit, j, "x"])
			(marks[j] as Array).append([cb[y] + u * s.length(), hit, i, "x"])
			_union(parent, i, j)
			var ang := _acute(r, s)
			if ang < MIN_ANGLE:
				bad.append({"pos": hit, "what": "roads cross at %d degrees" % int(ang), "road": "%s x %s" % [ra.name, rb.name]})


## roads: [{name, pts, width, closed, kind, (turning: bool or [start, end])}]; places: Vector2 or [name, Vector2, ...].
static func road_findings(roads_in: Array, places_in: Array = []) -> Dictionary:
	var roads := _norm(roads_in)
	var n := roads.size()
	var parent: Array = []
	var marks: Array = []
	for i in n:
		parent.append(i)
		marks.append([])
	var bad: Array = []
	var dead: Array = []
	for i in n:
		for j in range(i + 1, n):
			if (roads[i].rect as Rect2).intersects(roads[j].rect as Rect2):
				_cross(roads, i, j, marks, bad, parent)
	# --- the two ends of every open road
	for i in n:
		var r: Dictionary = roads[i]
		if bool(r.closed):
			continue
		var pts: PackedVector2Array = r.pts
		for e in 2:
			var end_p := pts[0] if e == 0 else pts[pts.size() - 1]
			var inner := pts[1] if e == 0 else pts[pts.size() - 2]
			var dir := (end_p - inner).normalized()
			var d_end := 0.0 if e == 0 else float(r.total)
			var best_cross := INF
			var cross_other := -1
			for m: Array in marks[i]:
				if String(m[3]) != "x":
					continue
				var l := absf(float(m[0]) - d_end)
				if l < best_cross:
					best_cross = l
					cross_other = int(m[2])
			var joined := false
			var bd := INF
			var bj := -1
			var bres: Array = []
			for j in n:
				if j == i or not (roads[j].rect as Rect2).grow(10.0).has_point(end_p):
					continue
				var res := _nearest_on(roads[j], end_p)
				var edge := float(res[0]) - float(roads[j].width) * 0.5
				if edge < bd:
					bd = edge
					bj = j
					bres = res
			var ahead := bj >= 0 and (float(bres[0]) < 0.5 or dir.dot(((bres[1] as Vector2) - end_p).normalized()) > 0.7)
			if bj >= 0 and bd <= 1.0:
				# ends on another road: a T junction, a corner, or the same road carrying on under another name
				joined = true
				_union(parent, i, bj)
				var o: Dictionary = roads[bj]
				var at_end := not bool(o.closed) and (float(bres[2]) < 1.5 or float(bres[2]) > float(o.total) - 1.5)
				var kind_m := "c" if at_end else "e"
				(marks[i] as Array).append([d_end, end_p, bj, kind_m])
				(marks[bj] as Array).append([float(bres[2]), bres[1], i, "c" if at_end else "t"])
				var ang := _acute(dir, bres[3])
				if not at_end and ang < MIN_ANGLE:
					bad.append({"pos": end_p, "what": "joins %s at %d degrees" % [o.name, int(ang)], "road": r.name})
			elif cross_other >= 0 and best_cross <= float(roads[cross_other].width) * 0.5 + 2.0:
				joined = true
			elif cross_other >= 0 and best_cross < 20.0:
				joined = true
				bad.append({"pos": end_p, "what": "a %d m stub pokes past the junction with %s and stops" % [int(best_cross), roads[cross_other].name], "road": r.name})
			elif bj >= 0 and bd <= 8.0 and ahead:
				bad.append({"pos": end_p, "what": "stops %.1f m short of the edge of %s" % [bd, roads[bj].name], "road": r.name})
				if bd <= JOIN_EXT:
					joined = true
					_union(parent, i, bj)
					(marks[i] as Array).append([d_end, end_p, bj, "e"])
					(marks[bj] as Array).append([float(bres[2]), bres[1], i, "t"])
			if not joined and not bool(r.t0 if e == 0 else r.t1) and String(r.kind) != "track":
				dead.append({"pos": end_p, "what": "dead end (no junction, no turning place)", "road": r.name, "kind": r.kind, "dir": dir})
	# --- pieces not joined to the main network
	var comp_len: Dictionary = {}
	for i in n:
		var c := _find(parent, i)
		comp_len[c] = float(comp_len.get(c, 0.0)) + float(roads[i].total)
	var main_c := -1
	for c: int in comp_len:
		if main_c < 0 or float(comp_len[c]) > float(comp_len[main_c]):
			main_c = c
	var islands: Array = []
	var comp_names: Dictionary = {}
	for i in n:
		var c := _find(parent, i)
		if c == main_c:
			continue
		if not comp_names.has(c):
			comp_names[c] = []
		(comp_names[c] as Array).append(i)
	for c: int in comp_names:
		var ids: Array = comp_names[c]
		var longest: int = ids[0]
		var names: Array = []
		for i: int in ids:
			names.append(roads[i].name)
			if float(roads[i].total) > float(roads[longest].total):
				longest = i
		var lp: PackedVector2Array = roads[longest].pts
		islands.append({"pos": lp[lp.size() / 2] if lp.size() > 2 else (lp[0] + lp[1]) * 0.5, "what": "%d road(s), %d m, not joined to the road network" % [ids.size(), int(comp_len[c])],
			"road": ", ".join(names), "from": lp[0], "to": lp[lp.size() - 1]})
	# --- junctions too close together on one road; junctions with five or more arms
	var all_marks: Array = []
	for i in n:
		var ml: Array = marks[i]
		ml.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
		for k in ml.size():
			all_marks.append([ml[k][1], i, float(ml[k][0])])
			if k == 0 or bool(roads[i].closed) and false:
				continue
			var gap := float(ml[k][0]) - float(ml[k - 1][0])
			if gap > 2.5 and gap < CLOSE_JUNCTIONS and int(ml[k][2]) != int(ml[k - 1][2]) and String(ml[k][3]) != "c" and String(ml[k - 1][3]) != "c":
				bad.append({"pos": ((ml[k][1] as Vector2) + (ml[k - 1][1] as Vector2)) * 0.5, "what": "two junctions %.1f m apart (with %s and %s)" % [gap, roads[int(ml[k - 1][2])].name, roads[int(ml[k][2])].name], "road": roads[i].name})
	var nodes: Array = []   # [pos, {road: arms}]
	for m: Array in all_marks:
		var node: Array = []
		for nd: Array in nodes:
			if (nd[0] as Vector2).distance_to(m[0]) < 6.0:
				node = nd
				break
		if node.is_empty():
			node = [m[0], {}]
			nodes.append(node)
		var ri := int(m[1])
		var rr: Dictionary = roads[ri]
		var through := bool(rr.closed) or (float(m[2]) > 6.0 and float(m[2]) < float(rr.total) - 6.0)
		(node[1] as Dictionary)[ri] = maxi(int((node[1] as Dictionary).get(ri, 0)), 2 if through else 1)
	for nd: Array in nodes:
		var arms := 0
		for ri: int in (nd[1] as Dictionary):
			arms += int((nd[1] as Dictionary)[ri])
		if arms >= 5:
			bad.append({"pos": nd[0], "what": "junction with %d arms" % arms, "road": roads[int((nd[1] as Dictionary).keys()[0])].name})
	# --- dead ends with nothing there
	var nothing: Array = []
	if not places_in.is_empty():
		for d: Dictionary in dead:
			var near := INF
			for pl: Variant in places_in:
				var pp: Vector2 = pl if pl is Vector2 else ((pl as Array)[1] as Vector2)
				near = minf(near, pp.distance_to(d.pos))
			d["nearest_place"] = near
			if near > NOTHING_R:
				nothing.append({"pos": d.pos, "what": "road ends at nothing (nearest building or place %d m away)" % int(near), "road": d.road})
	return {"dead_ends": dead, "islands": islands, "bad_junctions": bad, "ends_at_nothing": nothing, "junctions": nodes.size(),
		"total": dead.size() + islands.size() + bad.size() + nothing.size()}


## The NEW map's roads (data/map_plan.json through MapPlan.streets()) in the shape road_findings() takes.
## A road end that finishes in a turning circle or in a place counts as a turning place.
static func plan_roads() -> Array:
	var out: Array = []
	for st: Dictionary in MapPlan.streets():
		var pts := PackedVector2Array()
		for q: Array in st.get("pts", []):
			pts.append(Vector2(float(q[0]), float(q[1])))
		var closed := bool(st.get("closed", false))
		if closed and pts.size() > 2 and pts[0].distance_to(pts[pts.size() - 1]) < 0.1:
			pts.remove_at(pts.size() - 1)
		var ends: Array = st.get("ends", [null, null])
		out.append({"name": String(st["name"]), "pts": pts, "width": float(MapPlan.road_class(String(st["cls"])).get("w", 8.0)), "closed": closed,
			"kind": String(st["cls"]), "turning": [["circle", "lot"].has(str(ends[0])), ["circle", "lot"].has(str(ends[1]))]})
	return out


## Rule checks for the unit tests (empty = pass): the audit's road checks on the plan of the new map.
static func plan_selftest() -> Array:
	var places: Array = []
	for pl: Dictionary in MapPlan.places():
		places.append(Vector2(float(pl["x"]), float(pl["z"])))
	var f := road_findings(plan_roads(), places)
	var bad: Array = []
	for key: String in ["dead_ends", "islands", "bad_junctions", "ends_at_nothing"]:
		for row: Dictionary in f[key]:
			bad.append("map audit on the plan: %s at %.0f, %.0f: %s (%s)" % [key, (row["pos"] as Vector2).x, (row["pos"] as Vector2).y, String(row["what"]), String(row["road"])])
	print("[mapaudit] plan roads: %d streets, %d junctions, %d dead ends, %d islands, %d bad junctions, %d ends at nothing" % [
		plan_roads().size(), int(f["junctions"]), (f["dead_ends"] as Array).size(), (f["islands"] as Array).size(), (f["bad_junctions"] as Array).size(), (f["ends_at_nothing"] as Array).size()])
	return bad


# ============================================================================================ scene
static func _clean(s: String) -> String:
	return s.replace("@", "").rstrip("0123456789_")


static func _mesh_info(mesh: Mesh) -> Dictionary:
	var id := mesh.get_instance_id()
	if _mesh_cache.has(id):
		return _mesh_cache[id]
	var pts := PackedVector3Array()
	var seen: Dictionary = {}
	var raw := 0
	for s in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(s)
		if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
			continue
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		raw += v.size()
		for k in v.size():
			var key := Vector3i(roundi(v[k].x * 40.0), roundi(v[k].y * 40.0), roundi(v[k].z * 40.0))
			if not seen.has(key):
				seen[key] = pts.size()
				pts.append(v[k])
	var ab := mesh.get_aabb()
	var bottom := PackedVector3Array()
	var lim := ab.position.y + maxf(0.05, ab.size.y * 0.03)
	var low: Array = []
	for q in pts:
		if q.y <= lim:
			low.append(q)
	var step := maxi(1, low.size() / 8)
	var k2 := 0
	while k2 < low.size() and bottom.size() < 8:
		bottom.append(low[k2])
		k2 += step
	var info := {"pts": pts, "bottom": bottom, "aabb": ab, "raw": raw, "code": mesh is ArrayMesh and mesh.resource_path == "", "boxes": null}
	_mesh_cache[id] = info
	return info


## The separate boxes of a mesh built in code with Props.vc_box / vc_beam (8 corners each): [[corner points]].
static func _boxes(mesh: Mesh, info: Dictionary) -> Array:
	if info.boxes != null:
		return info.boxes
	var out: Array = []
	for s in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(s)
		if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null or arr[Mesh.ARRAY_INDEX] != null:
			continue
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if v.size() % 36 != 0:
			continue
		for b in v.size() / 36:
			var seen: Dictionary = {}
			var corners := PackedVector3Array()
			for k in 36:
				var q := v[b * 36 + k]
				var key := Vector3i(roundi(q.x * 100.0), roundi(q.y * 100.0), roundi(q.z * 100.0))
				if not seen.has(key):
					seen[key] = true
					corners.append(q)
			if corners.size() == 8:
				out.append(corners)
	info.boxes = out
	return out


static func _shape_pts(sh: Shape3D) -> PackedVector3Array:
	var id := sh.get_instance_id()
	if _shape_cache.has(id):
		return _shape_cache[id]
	var out := PackedVector3Array()
	if sh is BoxShape3D:
		var h := (sh as BoxShape3D).size * 0.5
		for x in [-1.0, 0.0, 1.0]:
			for y in [-1.0, 0.0, 1.0]:
				for z in [-1.0, 0.0, 1.0]:
					out.append(Vector3(x * h.x, y * h.y, z * h.z))
	elif sh is CylinderShape3D or sh is CapsuleShape3D or sh is SphereShape3D:
		var r := 0.5
		var hh := 0.5
		if sh is CylinderShape3D:
			r = (sh as CylinderShape3D).radius
			hh = (sh as CylinderShape3D).height * 0.5
		elif sh is CapsuleShape3D:
			r = (sh as CapsuleShape3D).radius
			hh = (sh as CapsuleShape3D).height * 0.5
		else:
			r = (sh as SphereShape3D).radius
			hh = r
		for y in [-1.0, 0.0, 1.0]:
			out.append(Vector3(0, y * hh, 0))
			for a in 8:
				out.append(Vector3(cos(a * TAU / 8.0) * r, y * hh, sin(a * TAU / 8.0) * r))
	elif sh is ConvexPolygonShape3D:
		out = (sh as ConvexPolygonShape3D).points
	elif sh is ConcavePolygonShape3D:
		var f := (sh as ConcavePolygonShape3D).get_faces()
		var step := maxi(1, f.size() / 20000)
		var k := 0
		while k < f.size():
			out.append(f[k])
			k += step
	_shape_cache[id] = out
	return out


static func _collect(n: Node, top: String, second: String, depth: int, objs: Array, skip_top: Array) -> void:
	if n is Node3D and not (n as Node3D).visible:
		return
	if n is RigidBody3D or n is CharacterBody3D or n is Area3D or n is AnimatableBody3D or n is Camera3D:
		return
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null and mi.transparency < 0.99:
			objs.append({"kind": "mesh", "node": n, "owner": top if second == "" else top + "/" + second, "top": top, "xf": mi.global_transform, "mesh": mi.mesh})
	elif n is MultiMeshInstance3D:
		var mmi := n as MultiMeshInstance3D
		var mm := mmi.multimesh
		if DisplayServer.get_name() == "headless":
			if mm != null:
				_mm_unread += mm.instance_count   # without a renderer every instance reads as "at the origin"
		elif mm != null and mm.mesh != null and mm.transform_format == MultiMesh.TRANSFORM_3D:
			var cnt := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
			for i in cnt:
				objs.append({"kind": "mm", "node": n, "owner": top if second == "" else top + "/" + second, "top": top, "xf": mmi.global_transform * mm.get_instance_transform(i), "mesh": mm.mesh})
	elif n is CollisionShape3D:
		var cs := n as CollisionShape3D
		var body := n.get_parent()
		if cs.shape != null and not cs.disabled and body is StaticBody3D and ((body as StaticBody3D).collision_layer & 1) != 0:
			var surf := String(body.get_meta("surface", ""))
			if not (cs.shape is ConcavePolygonShape3D and surf != ""):
				objs.append({"kind": "col", "node": n, "owner": top if second == "" else top + "/" + second, "top": top, "xf": cs.global_transform, "shape": cs.shape})
	for c in n.get_children():
		var t := top
		var s := second
		if depth == 0:
			t = _clean(String(c.name))
			if skip_top.has(String(c.name)) or skip_top.has(t):
				continue
		elif depth == 1:
			s = _clean(String(c.name))
		_collect(c, t, s, depth + 1, objs, skip_top)


static func _road_grid(roads: Array) -> Dictionary:
	var grid: Dictionary = {}
	for ri in roads.size():
		var r: Dictionary = roads[ri]
		if String(r.kind) == "track":
			continue   # race circuits and strips have their own walls, gates and cones
		var pts: PackedVector2Array = r.pts
		var np := pts.size()
		var segs := np if bool(r.closed) else np - 1
		var half := float(r.width) * 0.5
		for i in segs:
			var a := pts[i]
			var b := pts[(i + 1) % np]
			var x0 := floori((minf(a.x, b.x) - half) / CELL)
			var x1 := floori((maxf(a.x, b.x) + half) / CELL)
			var z0 := floori((minf(a.y, b.y) - half) / CELL)
			var z1 := floori((maxf(a.y, b.y) + half) / CELL)
			for cx in range(x0, x1 + 1):
				for cz in range(z0, z1 + 1):
					var c := Vector2((cx + 0.5) * CELL, (cz + 0.5) * CELL)
					var ab := b - a
					var t := clampf((c - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
					if c.distance_to(a + ab * t) > half + CELL * 0.75:
						continue
					var key := Vector2i(cx, cz)
					if not grid.has(key):
						grid[key] = []
					(grid[key] as Array).append([a, b, half, ri])
	return grid


## How far (m) the point is inside a road, past the margin (<= 0: not on a road). Sets _hr (road) and _hdir.
static func _depth(segs: Array, x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := -INF
	for sg: Array in segs:
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := float(sg[2]) - ROAD_MARGIN - p.distance_to(a + ab * t)
		if d > best:
			best = d
			_hr = int(sg[3])
			_hdir = ab.normalized()
	return best


static func _h(height_fn: Callable, x: float, z: float) -> float:
	var key := Vector2i(roundi(x * 2.0), roundi(z * 2.0))
	var v: Variant = _h_cache.get(key)
	if v == null:
		v = float(height_fn.call(x, z))
		_h_cache[key] = v
	return float(v)


static func _support(space: PhysicsDirectSpaceState3D, height_fn: Callable, at: Vector3) -> float:
	var s := float(height_fn.call(at.x, at.z))
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.02, 0), at - Vector3(0, 60.0, 0), 1)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			s = maxf(s, (hit.position as Vector3).y)
	return s


## opts: skip_top (Array of top node names), rays (bool, default true), bounds (Rect2: only judge things whose centre is
## inside), limit (half size of the map, default 452).
static func scene_findings(root: Node3D, roads_in: Array, height_fn: Callable, opts: Dictionary = {}) -> Dictionary:
	var roads := _norm(roads_in)
	var grid := _road_grid(roads)
	_h_cache.clear()
	var skip_top: Array = opts.get("skip_top", SKIP_TOP)
	var limit := float(opts.get("limit", 452.0))
	var has_bounds := opts.has("bounds")
	var bounds: Rect2 = opts.get("bounds", Rect2())
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state if bool(opts.get("rays", true)) and root.is_inside_tree() else null
	var objs: Array = []
	_mm_unread = 0
	_collect(root, "", "", 0, objs, skip_top)
	var on_road: Array = []
	var floating: Array = []
	var sunk: Array = []
	var judged := 0
	var high := 0
	last_buildings = []
	# ---------------------------------------------------------------- pass 1: boxes, on-road test
	var cands: Array = []      # things judged for floating / sunk
	for o: Dictionary in objs:
		var xf: Transform3D = o.xf
		var pts: PackedVector3Array
		var local: AABB
		var info: Dictionary = {}
		if String(o.kind) == "col":
			pts = _shape_pts(o.shape)
			if pts.is_empty():
				continue
			local = AABB(pts[0], Vector3.ZERO)
			for q in pts:
				local = local.expand(q)
		else:
			info = _mesh_info(o.mesh)
			pts = info.pts
			local = info.aabb
			if pts.is_empty():
				continue
		var box: AABB = xf * local
		var c := box.get_center()
		if absf(c.x) > limit or absf(c.z) > limit:
			continue
		if has_bounds and not bounds.has_point(Vector2(c.x, c.z)):
			continue
		o["box"] = box
		judged += 1
		var foot := maxf(box.size.x, box.size.z)
		if String(o.kind) != "col" and foot >= 3.0 and foot <= 80.0 and box.size.y >= 2.5 and last_buildings.size() < 6000:
			last_buildings.append([c.x, c.z, box.size.x, box.size.z, box.size.y])
		# --- on a road?
		var touches := false
		for cx in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
			for cz in range(floori(box.position.z / CELL), floori(box.end.z / CELL) + 1):
				if grid.has(Vector2i(cx, cz)):
					touches = true
					break
			if touches:
				break
		if touches and box.size.y > 0.05:
			var batch := foot > 12.0
			var clusters: Dictionary = {}
			for q in pts:
				var w: Vector3 = xf * q
				var segs: Variant = grid.get(Vector2i(floori(w.x / CELL), floori(w.z / CELL)))
				if segs == null:
					continue
				var d := _depth(segs, w.x, w.z)
				if d <= 0.0:
					continue
				var rel := w.y - (_h(height_fn, w.x, w.z) + 0.08)
				var ck := Vector2i(floori(w.x / 6.0), floori(w.z / 6.0)) if batch else Vector2i.ZERO
				var cl: Variant = clusters.get(ck)
				if cl == null:
					cl = {"n": 0, "band": 0, "lo": INF, "hi": -INF, "sum": Vector3.ZERO, "depth": 0.0, "road": _hr, "dir": _hdir}
					clusters[ck] = cl
				cl.n += 1
				cl.lo = minf(cl.lo, rel)
				cl.hi = maxf(cl.hi, rel)
				cl.sum += w
				if rel > RISE_MIN and rel < OVERHEAD:
					cl.band += 1
				if d > float(cl.depth):
					cl.depth = d
					cl.road = _hr
					cl.dir = _hdir
			for ck: Vector2i in clusters:
				var cl: Dictionary = clusters[ck]
				var spans: bool = not batch and float(cl.lo) < OVERHEAD and float(cl.hi) > RISE_MIN
				var enough: int = 2 if String(o.kind) == "col" else 3
				if int(cl.n) < enough or not (int(cl.band) >= 1 or spans):
					continue
				var pos: Vector3 = (cl.sum as Vector3) / float(cl.n)
				var blocks := float(cl.lo) < LOW_BLOCK
				var nm := _clean(String((o.node as Node).name))
				var road_name := String(roads[int(cl.road)].name)
				var what := ""
				if String(o.kind) == "col":
					what = "solid collider '%s' on %s, %.1f m into the road" % [nm, road_name, float(cl.depth)]
				elif blocks:
					what = "'%s' stands on %s: %.1f m into the road, up to %.1f m high" % [nm, road_name, float(cl.depth), float(cl.hi)]
				else:
					what = "'%s' hangs %.1f m over %s (%.1f m into the road)" % [nm, float(cl.lo), road_name, float(cl.depth)]
				on_road.append({"pos": pos, "what": what, "owner": o.owner, "size": box.size, "kind": o.kind, "blocks": blocks, "depth": float(cl.depth),
					"lo": float(cl.lo), "hi": float(cl.hi), "road": road_name, "dir": cl.dir, "path": String((o.node as Node).get_path()), "batch": batch})
		if String(o.kind) != "col":
			o["info"] = info
			cands.append(o)
	# a collider finding next to a visual finding is the same thing: keep the visual
	var vis_cells: Dictionary = {}
	for f: Dictionary in on_road:
		if String(f.kind) != "col":
			vis_cells[Vector2i(floori((f.pos as Vector3).x / 3.0), floori((f.pos as Vector3).z / 3.0))] = true
	var kept: Array = []
	for f: Dictionary in on_road:
		if String(f.kind) == "col":
			var k := Vector2i(floori((f.pos as Vector3).x / 3.0), floori((f.pos as Vector3).z / 3.0))
			var near := false
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					if vis_cells.has(k + Vector2i(dx, dz)):
						near = true
			if near:
				continue
		kept.append(f)
	on_road = kept
	# ---------------------------------------------------------------- pass 2: floating / sunk (whole things)
	if bool(opts.get("split", false)):
		cands = _split_cands(cands)   # merged batches: judge each separate piece of them (the new map's lots, signs)
	var shash: Dictionary = {}
	var state := PackedByteArray()   # 0 unknown, 1 held
	state.resize(cands.size())
	state.fill(0)
	var gaps: Array = []
	var queue: Array = []
	for i in cands.size():
		var o: Dictionary = cands[i]
		var box: AABB = o.box
		var foot := maxf(box.size.x, box.size.z)
		gaps.append(null)
		if foot > 60.0 or box.size.y < 0.06 or bool(o.get("parent", false)):
			continue
		for cx in range(floori(box.position.x / 6.0), floori(box.end.x / 6.0) + 1):
			for cz in range(floori(box.position.z / 6.0), floori(box.end.z / 6.0) + 1):
				var key := Vector2i(cx, cz)
				if not shash.has(key):
					shash[key] = []
				(shash[key] as Array).append(i)
		var xf: Transform3D = o.xf
		var gmin := INF
		var gmax := -INF
		var worst := box.get_center()
		for q: Vector3 in (o.info.bottom as PackedVector3Array):
			var w: Vector3 = xf * q
			var g := w.y - _support(space, height_fn, w)
			gmin = minf(gmin, g)
			if g > gmax:
				gmax = g
				worst = w
		if gmin == INF:
			continue
		gaps[i] = [gmin, gmax, worst]
		if gmin <= FLOAT_GAP:
			state[i] = 1
			queue.append(i)
	while not queue.is_empty():
		var i: int = queue.pop_back()
		var box: AABB = (cands[i].box as AABB).grow(0.2)
		for cx in range(floori(box.position.x / 6.0), floori(box.end.x / 6.0) + 1):
			for cz in range(floori(box.position.z / 6.0), floori(box.end.z / 6.0) + 1):
				for j: int in shash.get(Vector2i(cx, cz), []):
					if state[j] == 0 and box.intersects(cands[j].box as AABB):
						state[j] = 1
						queue.append(j)
	for i in cands.size():
		var o: Dictionary = cands[i]
		if gaps[i] == null and not bool(o.get("parent", false)):
			continue
		var box: AABB = o.box
		var foot := maxf(box.size.x, box.size.z)
		var g: Array = gaps[i] if gaps[i] != null else [0.0, 0.0, Vector3.ZERO]
		var nm := _clean(String((o.node as Node).name))
		var c := box.get_center()
		if false and String(o.kind) == "part" and state[i] == 1 and float(g[0]) > FLOAT_GAP + 0.1 and float(g[0]) <= 2.0 and box.size.y >= 0.5 and box.size.y >= 1.6 * foot:
			# (off: in a merged house batch the same shape is every window mullion; fences are judged as their own batches)
			# an upright post of a merged batch, held up only by the rails it carries: its foot must stand on something
			var foot_at := Vector3(c.x, box.position.y, c.z)
			var stands := false
			for j: int in shash.get(Vector2i(floori(c.x / 6.0), floori(c.z / 6.0)), []):
				var ob: AABB = cands[j].box
				if j != i and absf(ob.end.y - foot_at.y) < 0.15 and ob.grow(0.1).has_point(foot_at):
					stands = true
					break
			if not stands:
				floating.append({"pos": foot_at, "what": "'%s': a post ends %.2f m above the ground" % [nm, float(g[0])], "owner": o.owner, "size": box.size,
					"gap": float(g[0]), "type": "posts", "count": 1, "path": String((o.node as Node).get_path())})
		if gaps[i] != null and foot <= 25.0 and maxf(foot, box.size.y) >= 0.5 and box.size.y >= 0.15:
			if state[i] == 0:
				if float(g[0]) <= FLOAT_MAX:
					floating.append({"pos": Vector3(c.x, box.position.y, c.z), "what": "'%s' floats %.2f m above the ground" % [nm, float(g[0])], "owner": o.owner, "size": box.size,
						"gap": float(g[0]), "type": "floats", "path": String((o.node as Node).get_path())})
				else:
					high += 1
			elif float(g[0]) <= FLOAT_GAP and float(g[1]) > SLOPE_HANG and float(g[1]) <= 8.0 and foot >= 3.0 and box.size.y >= 1.5:
				floating.append({"pos": g[2], "what": "'%s' stands on a slope: one side hangs %.2f m in the air" % [nm, float(g[1])], "owner": o.owner, "size": box.size,
					"gap": float(g[1]), "type": "hangs", "path": String((o.node as Node).get_path())})
			var th := float(height_fn.call(c.x, c.z))
			var deep := th - box.position.y
			# a piece of a merged batch counts as sunk only when it is (nearly) all under the ground: a house's
			# foundation skirt going down a slope is meant to be partly buried
			var part_ok: bool = String(o.kind) != "part" or box.end.y < th + 0.3
			# ground strips (driveways, farm tracks, paths: named "Ground" by the lots builder) lie ON a slope: their
			# lowest corner is under the ground at their middle by construction - they are judged by the road checks
			if nm.to_lower().contains("ground"):
				part_ok = false
			if part_ok and box.size.y >= 0.4 and deep > maxf(0.8, box.size.y * 0.5) and deep < 12.0:
				sunk.append({"pos": Vector3(c.x, th, c.z), "what": "'%s' is buried %.2f m of its %.2f m" % [nm, deep, box.size.y], "owner": o.owner, "size": box.size,
					"deep": deep, "path": String((o.node as Node).get_path())})
		# --- posts of things built from boxes in code (fences, rails, sign legs): every upright post must reach the ground
		# (only low things - fences, rails, racks: on a building the same test would flag every window post)
		if bool(o.info.code) and String(o.kind) == "mesh" and box.size.y <= 3.0:
			var boxes := _boxes(o.mesh, o.info)
			if boxes.size() >= 2:
				var xf: Transform3D = o.xf
				var air: Dictionary = {}
				for corners: PackedVector3Array in boxes:
					var lo := Vector3(INF, INF, INF)
					var hi := -lo
					var lows := 0
					for q in corners:
						var w: Vector3 = xf * q
						lo = Vector3(minf(lo.x, w.x), minf(lo.y, w.y), minf(lo.z, w.z))
						hi = Vector3(maxf(hi.x, w.x), maxf(hi.y, w.y), maxf(hi.z, w.z))
					var hgt := hi.y - lo.y
					for q in corners:
						if (xf * q).y < lo.y + hgt * 0.05:
							lows += 1
					if lows != 4 or hgt < 0.5 or hgt < 1.6 * maxf(hi.x - lo.x, hi.z - lo.z):
						continue
					if maxf(hi.x - lo.x, hi.z - lo.z) < 0.07:   # --- rh1 seat --- chains, ropes, wires hang by design (swings)
						continue
					var at := Vector3((lo.x + hi.x) * 0.5, lo.y, (lo.z + hi.z) * 0.5)
					if absf(at.x) > limit or absf(at.z) > limit:
						continue
					var gap := at.y - _support(space, height_fn, at)
					if gap > FLOAT_GAP + 0.1 and gap <= 2.0:
						var ck := Vector2i(floori(at.x / 12.0), floori(at.z / 12.0))
						if not air.has(ck) or gap > float(air[ck][1]):
							air[ck] = [at, gap, int(air[ck][2]) + 1 if air.has(ck) else 1]
						else:
							air[ck][2] = int(air[ck][2]) + 1
				for ck: Vector2i in air:
					floating.append({"pos": air[ck][0], "what": "'%s': %d post(s) end %.2f m above the ground" % [nm, int(air[ck][2]), float(air[ck][1])], "owner": o.owner,
						"size": box.size, "gap": float(air[ck][1]), "type": "posts", "count": int(air[ck][2]), "path": String((o.node as Node).get_path())})
	last_stats = {"things": objs.size(), "judged": judged, "high_not_judged": high, "multimesh_not_read": _mm_unread}
	return {"on_road": on_road, "floating": floating, "sunk": sunk, "doors": [], "total": on_road.size() + floating.size() + sunk.size()}


## Replaces every merged batch (a code-built mesh wider than 12 m made of separate pieces) by its pieces; the batch
## itself stays as a "parent" for the posts check only.
static func _split_cands(cands: Array) -> Array:
	var out: Array = []
	for o: Dictionary in cands:
		var box: AABB = o.box
		if String(o.kind) != "mesh" or not bool(o.info.code) or maxf(box.size.x, box.size.z) <= 12.0:
			out.append(o)
			continue
		var parts := _parts(o.mesh)
		if parts.size() <= 1:
			out.append(o)
			continue
		o["parent"] = true
		out.append(o)
		var xf: Transform3D = o.xf
		for pt: Array in parts:
			out.append({"kind": "part", "node": o.node, "owner": o.owner, "top": o.top, "xf": xf, "mesh": o.mesh, "box": xf * (pt[0] as AABB),
				"info": {"bottom": pt[1], "code": false, "pts": PackedVector3Array(), "aabb": pt[0]}})
	return out


## The separate pieces of a mesh (triangles joined through shared corners): [[AABB, bottom points (up to 8)]], local.
static func _parts(mesh: Mesh) -> Array:
	var id := mesh.get_instance_id()
	if _parts_cache.has(id):
		return _parts_cache[id]
	var keys: Dictionary = {}
	var pos := PackedVector3Array()
	var par: Array = []   # an Array (shared by reference) so _find_p can shorten the paths
	for s in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(s)
		if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
			continue
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var uid := PackedInt32Array()
		uid.resize(v.size())
		for k in v.size():
			var key := Vector3i(roundi(v[k].x * 50.0), roundi(v[k].y * 50.0), roundi(v[k].z * 50.0))
			var u: Variant = keys.get(key)
			if u == null:
				u = pos.size()
				keys[key] = u
				pos.append(v[k])
				par.append(int(u))
			uid[k] = int(u)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var n := idx.size() if not idx.is_empty() else v.size()
		var t := 0
		while t + 2 < n:
			var a := uid[idx[t]] if not idx.is_empty() else uid[t]
			for m in [1, 2]:
				var b := uid[idx[t + m]] if not idx.is_empty() else uid[t + m]
				var ra := _find_p(par, a)
				var rb := _find_p(par, b)
				if ra != rb:
					par[rb] = ra
			t += 3
	var comp: Dictionary = {}
	var boxes: Array = []
	var member := PackedInt32Array()
	member.resize(pos.size())
	for i in pos.size():
		var r := _find_p(par, i)
		var ci: Variant = comp.get(r)
		if ci == null:
			ci = boxes.size()
			comp[r] = ci
			boxes.append(AABB(pos[i], Vector3.ZERO))
		else:
			boxes[int(ci)] = (boxes[int(ci)] as AABB).expand(pos[i])
		member[i] = int(ci)
	var lows: Array = []
	for b in boxes.size():
		lows.append([])
	for i in pos.size():
		var b: AABB = boxes[member[i]]
		if pos[i].y <= b.position.y + maxf(0.05, b.size.y * 0.03):
			(lows[member[i]] as Array).append(pos[i])
	var out: Array = []
	for b in boxes.size():
		var low: Array = lows[b]
		var bottom := PackedVector3Array()
		var step := maxi(1, low.size() / 8)
		var k := 0
		while k < low.size() and bottom.size() < 8:
			bottom.append(low[k])
			k += step
		out.append([boxes[b], bottom])
	_parts_cache[id] = out
	return out


static func _find_p(par: Array, i: int) -> int:
	while int(par[i]) != i:
		par[i] = par[int(par[i])]
		i = int(par[i])
	return i


static func by_owner(list: Array, top_only: bool = false) -> Array:
	var cnt: Dictionary = {}
	for f: Dictionary in list:
		var k := String(f.get("owner", "?"))
		if top_only:
			k = k.get_slice("/", 0)
		cnt[k] = int(cnt.get(k, 0)) + 1
	var out: Array = []
	for k: String in cnt:
		out.append([k, int(cnt[k])])
	out.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	return out


# ============================================================================================ today's map
static func today_roads() -> Array:
	var out: Array = []
	out.append({"name": "Main Street", "pts": PackedVector2Array([Vector2(MapBuilder.MAIN_FROM, 0), Vector2(MapBuilder.MAIN_TO, 0)]), "width": MapBuilder.ROAD_W, "closed": false, "kind": "asphalt"})
	var loop := PackedVector2Array()
	for i in 160:
		loop.append(MapBuilder.loop_point(float(i) / 160.0 * TAU))
	out.append({"name": "Loop road", "pts": loop, "width": MapBuilder.ROAD_W, "closed": true, "kind": "asphalt"})
	var own := MapBuilder.SIDE_ROADS.size()
	var k := 0
	for sr: Array in MapBuilder.side_roads():
		var pts := PackedVector2Array()
		for q: Variant in sr[0]:
			pts.append(q as Vector2)
		var a := pts[0]
		var b := pts[pts.size() - 1]
		out.append({"name": "%s %d (%d,%d > %d,%d)" % ["side road" if k < own else "seat road", k, int(a.x), int(a.y), int(b.x), int(b.y)], "pts": pts, "width": float(sr[1]), "closed": false, "kind": "track" if float(sr[1]) > 12.5 else String(sr[2])})
		k += 1
	out.append({"name": "Ranch drive", "pts": PackedVector2Array([Vector2(-172, 0), Vector2(-216, 0)]), "width": 7.0, "closed": false, "kind": "dirt"})
	out.append({"name": "Plaza side street", "pts": PackedVector2Array([Vector2(176, 4), Vector2(176, 37)]), "width": 8.0, "closed": false, "kind": "asphalt"})
	out.append({"name": "Castle road", "pts": PoiCastle.road(), "width": PoiCastle.ROAD_W, "closed": false, "kind": "dirt"})
	out.append({"name": "Raceway trail", "pts": PoiRaceway._trail_pts(), "width": 6.0, "closed": false, "kind": "dirt"})
	out.append({"name": "Raceway circuit", "pts": PoiRaceway.line(), "width": PoiRaceway.HALF_W * 2.0, "closed": true, "kind": "track"})
	return out


static func _plain(v: Variant) -> Variant:
	if v is Vector2:
		return [snappedf((v as Vector2).x, 0.01), snappedf((v as Vector2).y, 0.01)]
	if v is Vector3:
		return [snappedf((v as Vector3).x, 0.01), snappedf((v as Vector3).y, 0.01), snappedf((v as Vector3).z, 0.01)]
	if v is PackedVector2Array:
		var out: Array = []
		for q in (v as PackedVector2Array):
			out.append([snappedf(q.x, 0.01), snappedf(q.y, 0.01)])
		return out
	if v is Array:
		var out2: Array = []
		for q: Variant in (v as Array):
			out2.append(_plain(q))
		return out2
	if v is Dictionary:
		var d: Dictionary = {}
		for k: Variant in (v as Dictionary):
			d[String(k)] = _plain((v as Dictionary)[k])
		return d
	if v is float:
		return snappedf(float(v), 0.001)
	return v


static func run(main: Node, p: Node3D) -> void:
	if MapPlan.on():   # the new map has its own audit (per district, what the map builders built)
		await (load("res://tools/map_audit_new.gd") as GDScript).call("run", main, p)
		return
	var tree := main.get_tree()
	var world := main.get("world") as Node3D
	await tree.create_timer(6.0).timeout
	main.get_node("/root/Game").set("minutes", 13.0 * 60.0)   # midday (looked up by path: this file also loads without the game's autoloads)
	DirAccess.make_dir_recursive_absolute("res://shots/full")
	var roads := today_roads()
	var hf := func(x: float, z: float) -> float: return MapBuilder.height(x, z)
	var t0 := Time.get_ticks_msec()
	var sf := scene_findings(world, roads, hf, {})
	var t1 := Time.get_ticks_msec()
	var places: Array = []
	for b: Array in last_buildings:
		if float(b[2]) >= 4.0 or float(b[3]) >= 4.0:
			places.append(Vector2(float(b[0]), float(b[1])))
	for pl: Array in Ext.places():
		places.append(pl[1])
	for pl: Array in Poi.MAP_LABELS:
		places.append(pl[1])
	var rf := road_findings(roads, places)
	print("[mapaudit] roads: %d (%d junctions) | dead ends %d | islands %d | bad junctions %d | ends at nothing %d" % [
		roads.size(), int(rf.junctions), (rf.dead_ends as Array).size(), (rf.islands as Array).size(), (rf.bad_junctions as Array).size(), (rf.ends_at_nothing as Array).size()])
	for key: String in ["dead_ends", "islands", "bad_junctions", "ends_at_nothing"]:
		for f: Dictionary in rf[key]:
			print("[mapaudit]   %s @ (%d, %d): %s - %s" % [key, int((f.pos as Vector2).x), int((f.pos as Vector2).y), f.road, f.what])
	var blocks := 0
	var hangs := 0
	var cols := 0
	for f: Dictionary in sf.on_road:
		if String(f.kind) == "col":
			cols += 1
		elif bool(f.blocks):
			blocks += 1
		else:
			hangs += 1
	var fl := {"floats": 0, "hangs": 0, "posts": 0}
	for f: Dictionary in sf.floating:
		fl[String(f.type)] = int(fl[String(f.type)]) + 1
	print("[mapaudit] scene: %d things, %d judged, %.1f s | on road %d (stand on it %d, hang low over it %d, colliders only %d) | floating %d (whole thing %d, one side over a slope %d, posts in the air %d) | sunk %d | high and unheld, not judged %d | MultiMesh instances not read (no window) %d" % [
		int(last_stats.things), int(last_stats.judged), float(t1 - t0) / 1000.0, (sf.on_road as Array).size(), blocks, hangs, cols,
		(sf.floating as Array).size(), int(fl.floats), int(fl.hangs), int(fl.posts), (sf.sunk as Array).size(), int(last_stats.high_not_judged), int(last_stats.multimesh_not_read)])
	for key: String in ["on_road", "floating", "sunk"]:
		print("[mapaudit] %s by maker: %s" % [key, str(by_owner(sf[key], true).slice(0, 25))])
		print("[mapaudit] %s by maker (detail): %s" % [key, str(by_owner(sf[key]).slice(0, 40))])
		var shown := 0
		for f: Dictionary in sf[key]:
			if shown < 400:
				print("[mapaudit]   %s @ (%d, %d, %d) [%s] %s" % [key, int((f.pos as Vector3).x), int((f.pos as Vector3).y), int((f.pos as Vector3).z), f.owner, f.what])
			shown += 1
	var out := {"half": MapBuilder.HALF, "roads": _plain(roads), "road_findings": _plain(rf), "scene_findings": _plain(sf), "buildings": _plain(last_buildings), "stats": last_stats}
	var fa := FileAccess.open("res://shots/full/map_audit_today.json", FileAccess.WRITE)
	fa.store_string(JSON.stringify(out))
	fa.close()
	print("[mapaudit] wrote shots/full/map_audit_today.json")
	# --- pictures of the worst findings, as a driver sees them
	if DisplayServer.get_name() != "headless":
		var cam := Camera3D.new()
		cam.fov = 70.0
		cam.far = 900.0
		world.add_child(cam)
		if main.has_method("_attach_fx"):
			main.call("_attach_fx", cam)
		cam.current = true
		var picks: Array = []
		var sorted: Array = (sf.on_road as Array).filter(func(f: Dictionary) -> bool: return String(f.kind) != "col" and bool(f.blocks))
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.depth) * minf(float(a.hi), 6.0) > float(b.depth) * minf(float(b.hi), 6.0))
		for f: Dictionary in sorted:
			var far_enough := true
			for g: Dictionary in picks:
				if (g.pos as Vector3).distance_to(f.pos) < 70.0:
					far_enough = false
			if far_enough:
				picks.append(f)
			if picks.size() >= 6:
				break
		var fsorted: Array = (sf.floating as Array).duplicate()
		fsorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.gap) > float(b.gap))
		var fpicks: Array = []
		for f: Dictionary in fsorted:
			var far_enough := true
			for g: Dictionary in fpicks:
				if (g.pos as Vector3).distance_to(f.pos) < 70.0:
					far_enough = false
			if far_enough:
				fpicks.append(f)
			if fpicks.size() >= 4:
				break
		var idx := 0
		for f: Dictionary in picks + fpicks:
			var pos: Vector3 = f.pos
			var dir2: Vector2 = f.get("dir", Vector2(1, 0))
			if dir2.length() < 0.5:
				dir2 = Vector2(1, 0)
			var gy := MapBuilder.height(pos.x, pos.z)
			var dist := clampf(maxf((f.size as Vector3).x, (f.size as Vector3).z) * 1.2 + 9.0, 11.0, 26.0)
			var from := Vector3(pos.x - dir2.x * dist, 0, pos.z - dir2.y * dist)
			from.y = maxf(MapBuilder.height(from.x, from.z), gy) + 3.2
			cam.global_position = from
			cam.look_at(Vector3(pos.x, gy + 1.2, pos.z), Vector3.UP)
			p.global_position = from + Vector3(0, 60, 0)
			await tree.create_timer(1.6).timeout
			await RenderingServer.frame_post_draw
			var tag := "road" if f.has("depth") else "float"
			main.get_viewport().get_texture().get_image().save_png("res://shots/full/map_today_bad_%d_%s.png" % [idx, tag])
			print("[mapaudit] picture %d (%s) @ (%d, %d): [%s] %s" % [idx, tag, int(pos.x), int(pos.z), f.owner, f.what])
			idx += 1
	print("[mapaudit] DONE")
	await tree.create_timer(0.3).timeout
	tree.quit()
