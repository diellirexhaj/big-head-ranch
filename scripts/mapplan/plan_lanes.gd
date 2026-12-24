extends RefCounted
## The traffic lane graph of the new map "Evergreen Valley", made from the plan (docs/full/MAP_PLAN.md 2.8):
## MapPlan.lane_edges() and MapPlan.nodes() go in, TrafficGraph.segs / nodes come out, so the cars drive exactly
## the roads the plan draws. TrafficGraph.build() calls build() when MapPlan.on().
## - Every road piece gets a lane each way, right of its centre line by a distance that suits its class (the ring's
##   outer lane, the middle of a street's half, clear of the kerb bays on a street that has them).
## - Every junction is built by its type in the plan: light, stop for the side road, give way, all-way stop, bend,
##   turning circle (one sweep round the circle), road end.
## - A roundabout is a one-way circle (counter-clockwise, radius RR): a piece of ring lane in front of every arm,
##   and between two arms a small junction where the cars from the arm give way and join, and the cars for the
##   next arm leave. A long side of the circle gets a ring lane of its own between a joining and a leaving junction.
## Deterministic: plain data in, the same graph on every PC.
## No class_name (a part of the new map, loaded by path): const PlanLanes := preload("res://scripts/mapplan/plan_lanes.gd")

const RR := 12.0          # roundabout: radius of the lane circle (the kerb circle is 15 m in the plan)
const ARM_D := 16.5       # roundabout: the lanes of an arm end this far from the centre
const ARM_OFF := 3.0      # roundabout: a lane is at most this far from its road's centre line at the mouth of an arm
const TAPER := 45.0       # ... and comes in from its own distance over this many metres
const ACROSS := 8.0       # roundabout: length of the piece of ring lane in front of an arm
const ZONE_C := 5.0       # roundabout: length of a joining / leaving piece
const GAP_MIN := 6.5      # roundabout: a ring lane between two arms is at least this long (one car)
const RING_V := 6.5       # roundabout: speed on the circle (m/s)
const MIN_EDGE := 14.0    # a road piece shorter than this is part of the junction next to it
const STEP := 4.0         # a lane has a point at least this often (heights follow the road)
const LIFT := 0.02        # tyres stand this far above the plan's road height
const CIRCLE_R := 7.5     # turning circle: radius of the sweep (the kerb circle is 11 m)
const KIND_PLAIN := 0
const KIND_SIGNAL := 1
const KIND_STOP := 2      # the side road stops
const KIND_ALLWAY := 3
const KIND_GIVE := 4
const KIND_RING := 5      # a piece of a roundabout
const KIND_CIRCLE := 6
const KIND_BEND := 7
const KIND_END := 8
const LANE_OFF := {"highway": 5.25, "main": 2.4, "road": 2.25, "street": 2.0, "lane": 1.55}
const BAY_OFF := 0.45     # street with kerb bays: the lane on the bay side runs this close to the centre line


class PEdge extends RefCounted:
	var id := 0                 # plan edge id
	var a := 0                  # plan node ids
	var b := 0
	var pts := PackedVector2Array()
	var ys := PackedFloat32Array()
	var cum := PackedFloat32Array()
	var total := 0.0
	var speed := 10.0
	var prio := 1
	var width := 8.0
	var cls := "street"
	var off_f := 2.0            # lane a -> b: metres right of the centre line
	var off_r := 2.0            # lane b -> a
	var ta := 5.0               # lanes are cut back this far from node a / node b
	var tb := 5.0
	var rb_a := false           # node a / b is a roundabout
	var rb_b := false
	var district := ""

	func measure() -> void:
		cum = PackedFloat32Array()
		total = 0.0
		for i in pts.size():
			cum.append(total)
			if i < pts.size() - 1:
				total += pts[i].distance_to(pts[i + 1])

	## Point on the centre line `d` metres from node a.
	func at(d: float) -> Vector2:
		d = clampf(d, 0.0, total)
		var i := clampi(cum.bsearch(d, true) - 1, 0, pts.size() - 2)
		var seg := cum[i + 1] - cum[i]
		return pts[i].lerp(pts[i + 1], (d - cum[i]) / seg if seg > 0.001 else 0.0)

	func y_at(d: float) -> float:
		d = clampf(d, 0.0, total)
		var i := clampi(cum.bsearch(d, true) - 1, 0, pts.size() - 2)
		var seg := cum[i + 1] - cum[i]
		return lerpf(ys[i], ys[i + 1], (d - cum[i]) / seg if seg > 0.001 else 0.0)


static var edges: Array = []          # PEdge, in lane order: lanes 2k and 2k+1 belong to edges[k]
static var edge_of_plan: Dictionary = {}   # plan edge id -> index in `edges` (a tiny piece: the piece it was joined to)
static var stats: Dictionary = {}


# ============================================================================================ building
static func build() -> void:
	if TrafficGraph.plan_graph and not TrafficGraph.segs.is_empty():
		# the lanes stand already: only forget who was driving on them
		for sg0 in TrafficGraph.segs:
			(sg0 as TrafficGraph.Seg).cars.clear()
		for j0 in TrafficGraph.nodes:
			(j0 as TrafficGraph.Junction).clear()
		return
	var t0 := Time.get_ticks_msec()
	TrafficGraph.segs.clear()
	TrafficGraph.nodes.clear()
	TrafficGraph.oneway_from = 1 << 30
	TrafficGraph.plan_graph = true
	edges.clear()
	edge_of_plan.clear()
	TrafficGraph.rbs.clear()
	# --- the road pieces that carry traffic
	var inc: Dictionary = {}    # plan node id -> Array of PEdge
	for d: Dictionary in MapPlan.lane_edges():
		var e := PEdge.new()
		e.id = int(d["id"])
		e.a = int(d["a"])
		e.b = int(d["b"])
		e.pts = (d["pts"] as PackedVector2Array).duplicate()
		e.ys = (d["ys"] as PackedFloat32Array).duplicate()
		e.speed = float(d["speed"])
		e.prio = int(d["prio"])
		e.width = float(d["width"])
		e.cls = String(d["cls"])
		e.district = String(MapPlan.edge(e.id).get("district", ""))
		e.measure()
		edges.append(e)
		for n: int in [e.a, e.b]:
			if not inc.has(n):
				inc[n] = []
			(inc[n] as Array).append(e)
	# --- a tiny piece next to a junction (the plan has three, 1.5 to 6 m long) becomes part of the road behind it
	var changed := true
	while changed:
		changed = false
		for e: PEdge in edges:
			if e.total >= MIN_EDGE:
				continue
			var x := -1
			if (inc[e.a] as Array).size() == 2 and _type(e.a) != "roundabout":
				x = e.a
			elif (inc[e.b] as Array).size() == 2 and _type(e.b) != "roundabout":
				x = e.b
			if x < 0:
				continue
			var far := e.b if x == e.a else e.a
			var f: PEdge = (inc[x] as Array)[0] if (inc[x] as Array)[0] != e else (inc[x] as Array)[1]
			if f == e or far == x:
				continue
			var ep := e.pts.duplicate()
			var ey := e.ys.duplicate()
			if x != e.a:
				ep.reverse()
				ey.reverse()
			# ep runs from x to far
			if f.b == x:
				for i in range(1, ep.size()):
					f.pts.append(ep[i])
					f.ys.append(ey[i])
				f.b = far
			else:
				ep.reverse()
				ey.reverse()
				ep.resize(ep.size() - 1)
				ey.resize(ey.size() - 1)
				ep.append_array(f.pts)
				ey.append_array(f.ys)
				f.pts = ep
				f.ys = ey
				f.a = far
			f.measure()
			edges.erase(e)
			inc.erase(x)
			(inc[far] as Array).erase(e)
			(inc[far] as Array).append(f)
			edge_of_plan[e.id] = f.id
			changed = true
			break
	var by_id: Dictionary = {}
	for k in edges.size():
		by_id[(edges[k] as PEdge).id] = k
	for pid: int in edge_of_plan.keys():
		edge_of_plan[pid] = by_id.get(int(edge_of_plan[pid]), -1)
	for pid: int in by_id:
		edge_of_plan[pid] = by_id[pid]
	# --- how far right of the centre line each lane runs (clear of the kerb bays where a street has them)
	for e: PEdge in edges:
		var off := float(LANE_OFF.get(e.cls, 2.0))
		e.off_f = off
		e.off_r = off
	for bay: Dictionary in MapPlan.parking_bays():
		if String(bay.get("kind", "")) != "kerb":
			continue
		var bx := float(bay["x"])
		var bz := float(bay["z"])
		var nr := MapPlan.nearest_road(bx, bz)
		if nr.is_empty() or not edge_of_plan.has(int(nr["edge"])) or int(edge_of_plan[int(nr["edge"])]) < 0:
			continue
		var e: PEdge = edges[int(edge_of_plan[int(nr["edge"])])]
		var p: Vector3 = nr["point"]
		var dr: Vector3 = nr["dir"]
		var side := (bx - p.x) * (-dr.z) + (bz - p.z) * dr.x    # > 0: right of a -> b
		if side > 0.0:
			e.off_f = minf(e.off_f, BAY_OFF)
		else:
			e.off_r = minf(e.off_r, BAY_OFF)
	# --- how far the lanes are cut back at each junction
	var circles: Dictionary = {}   # plan node id -> radius
	for ci: Dictionary in MapPlan.circles():
		for n: Dictionary in MapPlan.nodes():
			if absf(float(n["x"]) - float(ci["x"])) < 1.0 and absf(float(n["z"]) - float(ci["z"])) < 1.0:
				circles[int(n["id"])] = float(ci["r"])
	for nid: int in inc:
		var arms: Array = inc[nid]
		var npos := _npos(nid)
		var dirs: Array = []
		for e: PEdge in arms:
			dirs.append(_arm_dir(e, e.a == nid, npos))
		for i in arms.size():
			var e: PEdge = arms[i]
			var t := 5.0
			var rb := false
			if _type(nid) == "roundabout" and arms.size() >= 2:
				t = ARM_D
				rb = true
			elif arms.size() == 1:
				t = float(circles[nid]) + 3.0 if circles.has(nid) else 6.0
			elif arms.size() == 2:
				t = 4.0
			else:
				for j in arms.size():
					if j == i:
						continue
					var sn := absf((dirs[i] as Vector2).cross(dirs[j]))
					t = maxf(t, (arms[j] as PEdge).width * 0.5 / maxf(sn, 0.55) + 1.0)
				t = clampf(t, 5.0, 13.0)
			if e.a == nid:
				e.ta = t
				e.rb_a = rb
			if e.b == nid:
				e.tb = t
				e.rb_b = rb
	for e: PEdge in edges:
		if e.total < e.ta + e.tb + 6.0:
			var f := maxf(0.1, (e.total - 6.0) / (e.ta + e.tb))
			e.ta *= f
			e.tb *= f
	# --- two lanes per road piece
	for e: PEdge in edges:
		_lane(e, true)
		_lane(e, false)
	TrafficGraph.oneway_from = TrafficGraph.segs.size()
	# --- junctions (a roundabout adds its ring lanes here, after the two-way lanes)
	var normal: Array = []      # [Junction, Array of [PEdge, at_a]]
	var rings: Array = []       # [plan node id, arms]
	var ids: Array = inc.keys()
	ids.sort()
	for nid: int in ids:
		var arms: Array = inc[nid]
		var ty := _type(nid)
		if ty == "roundabout" and arms.size() >= 2:
			rings.append([nid, arms])
			continue
		var kind := KIND_PLAIN
		match ty:
			"signal": kind = KIND_SIGNAL
			"stop_side_road": kind = KIND_STOP
			"all_way_stop": kind = KIND_ALLWAY
			"t_give_way": kind = KIND_GIVE
			"turning_circle": kind = KIND_CIRCLE
			"ends_in_place": kind = KIND_END
		if arms.size() == 2:
			kind = KIND_BEND
		elif arms.size() == 1 and kind != KIND_CIRCLE:
			kind = KIND_END
		var j := _junction(_npos(nid), kind, nid)
		for e: PEdge in arms:
			var k := int(edge_of_plan[e.id])
			j.edges.append(k)
			var at_a := e.a == nid
			var lin := 2 * k + (1 if at_a else 0)
			var lout := 2 * k + (0 if at_a else 1)
			j.ins.append(lin)
			j.outs.append(lout)
			(TrafficGraph.segs[lin] as TrafficGraph.Seg).node = j.id
			(TrafficGraph.segs[lout] as TrafficGraph.Seg).from_node = j.id
		normal.append([j, nid])
	var ring_work: Array = []
	for row: Array in rings:
		ring_work.append(_ring_lanes(int(row[0]), row[1]))
	TrafficGraph.lanes = TrafficGraph.segs.size()
	TrafficGraph.lane_len = 0.0
	TrafficGraph.lane_starts.clear()
	for l in TrafficGraph.lanes:
		TrafficGraph.lane_starts.append(TrafficGraph.lane_len)
		TrafficGraph.lane_len += (TrafficGraph.segs[l] as TrafficGraph.Seg).length
	# --- curves through the junctions, who gives way, who stops
	for row: Array in normal:
		var j: TrafficGraph.Junction = row[0]
		var nid := int(row[1])
		if j.kind == KIND_CIRCLE and circles.has(nid):
			_circle_conn(j, j.ins[0], j.outs[0])
		else:
			for a in j.ins:
				for b in j.outs:
					if b == TrafficGraph.twin(a) and j.edges.size() > 1:
						continue
					_conn(j, a, b)
		_rules(j)
	for w: Dictionary in ring_work:
		_ring_conns(w)
	for jn in TrafficGraph.nodes:
		_conflicts(jn)
	var curves := TrafficGraph.segs.size() - TrafficGraph.lanes
	stats = {"junctions": TrafficGraph.nodes.size(), "lanes": TrafficGraph.lanes, "metres": TrafficGraph.lane_len, "curves": curves,
		"roundabouts": TrafficGraph.rbs.size(), "ring_lanes": TrafficGraph.lanes - TrafficGraph.oneway_from, "ms": Time.get_ticks_msec() - t0}
	print("[traffic] lane graph from the plan: %d junctions, %d lanes (%.0f m), %d junction curves, %d roundabouts with %d ring lanes, built in %d ms" % [
		TrafficGraph.nodes.size(), TrafficGraph.lanes, TrafficGraph.lane_len, curves, TrafficGraph.rbs.size(), TrafficGraph.lanes - TrafficGraph.oneway_from, Time.get_ticks_msec() - t0])


static func _type(nid: int) -> String:
	return String(MapPlan.node(nid).get("type", ""))


static func _npos(nid: int) -> Vector2:
	var n := MapPlan.node(nid)
	return Vector2(float(n.get("x", 0.0)), float(n.get("z", 0.0)))


## Which way an arm leaves its junction (looked at a little way out, so a kink right at the node does not matter).
static func _arm_dir(e: PEdge, at_a: bool, npos: Vector2) -> Vector2:
	var d := minf(12.0, e.total * 0.45)
	var p := e.at(d) if at_a else e.at(e.total - d)
	return (p - npos).normalized()


static func _junction(pos: Vector2, kind: int, plan: int) -> TrafficGraph.Junction:
	var j := TrafficGraph.Junction.new()
	j.id = TrafficGraph.nodes.size()
	j.pos = pos
	j.kind = kind
	j.plan = plan
	TrafficGraph.nodes.append(j)
	return j


static func _seg(pts: PackedVector2Array, ys: PackedFloat32Array, kind: int) -> TrafficGraph.Seg:
	var sg := TrafficGraph.Seg.new()
	sg.id = TrafficGraph.segs.size()
	sg.kind = kind
	sg.pts = pts
	sg.ys = ys
	sg.lift = LIFT
	var total := 0.0
	for i in pts.size():
		sg.cum.append(total)
		if i < pts.size() - 1:
			total += pts[i].distance_to(pts[i + 1])
	sg.length = total
	TrafficGraph.segs.append(sg)
	return sg


## One direction of a road piece: the centre line cut back at both junctions, a point at least every STEP metres,
## moved to the right by the lane's distance (which narrows towards a roundabout).
static func _lane(e: PEdge, fwd: bool) -> void:
	var off := e.off_f if fwd else e.off_r
	var t0 := e.ta if fwd else e.tb          # cut back at the start of this lane ...
	var t1 := e.tb if fwd else e.ta          # ... and at its end (metres along the direction of travel)
	var rb0 := e.rb_a if fwd else e.rb_b
	var rb1 := e.rb_b if fwd else e.rb_a
	var d0 := t0
	var d1 := e.total - t1
	var marks := PackedFloat32Array()
	var steps := maxi(1, int(ceil((d1 - d0) / STEP)))
	for k in steps + 1:
		marks.append(d0 + (d1 - d0) * float(k) / float(steps))
	for i in range(1, e.pts.size() - 1):
		var c := e.cum[i] if fwd else e.total - e.cum[i]
		if c > d0 + 1.0 and c < d1 - 1.0:
			marks.append(c)
	marks.sort()
	var line := PackedVector2Array()
	var ys := PackedFloat32Array()
	var offs := PackedFloat32Array()
	for m in marks:
		var dd := m if fwd else e.total - m      # metres from node a
		line.append(e.at(dd))
		ys.append(e.y_at(dd))
		var o := off
		if off > ARM_OFF:
			if rb0:
				o = minf(o, lerpf(ARM_OFF, off, smoothstep(0.0, TAPER, m - d0)))
			if rb1:
				o = minf(o, lerpf(ARM_OFF, off, smoothstep(0.0, TAPER, d1 - m)))
		offs.append(o)
	var lane := PackedVector2Array()
	for i in line.size():
		var a := line[maxi(i - 1, 0)]
		var b := line[mini(i + 1, line.size() - 1)]
		var fw := (b - a).normalized()
		lane.append(line[i] + Vector2(-fw.y, fw.x) * offs[i])
	var sg := _seg(lane, ys, 0)
	sg.limit = e.speed
	sg.prio = e.prio
	sg.width = e.width
	sg.road = e.id
	sg.off = offs[offs.size() - 1]
	sg.fwd = fwd
	# bends in the road: no faster than the bend allows (a hairpin on Castle Road is walked round), braking in good time
	var caps := PackedFloat32Array()
	caps.resize(marks.size())
	caps.fill(e.speed)
	var slow := false
	for i in range(1, e.pts.size() - 1):
		var a2 := e.pts[i] - e.pts[i - 1]
		var b2 := e.pts[i + 1] - e.pts[i]
		var ang := absf(a2.angle_to(b2))
		if ang < 0.02:
			continue
		var vmax := clampf(sqrt(3.2 * (a2.length() + b2.length()) * 0.5 / ang), 4.0, e.speed)
		if vmax > e.speed - 0.5:
			continue
		var reach := maxf(5.0, minf(a2.length(), b2.length()) * 0.5)
		var at_d := e.cum[i] if fwd else e.total - e.cum[i]
		for k in marks.size():
			if absf(marks[k] - at_d) <= reach:
				caps[k] = minf(caps[k], vmax)
				slow = true
	if slow and sg.pts.size() == caps.size():
		for k in range(caps.size() - 2, -1, -1):
			caps[k] = minf(caps[k], sqrt(caps[k + 1] * caps[k + 1] + 2.0 * 1.8 * (sg.cum[k + 1] - sg.cum[k])))
		sg.caps = caps


## Cubic curve from p0 (heading d0) to p3 (heading d1).
static func _bez(p0: Vector2, d0: Vector2, p3: Vector2, d1: Vector2, pull: float = 0.39) -> PackedVector2Array:
	var dist := p0.distance_to(p3)
	var k := dist * pull
	var c1 := p0 + d0 * k
	var c2 := p3 - d1 * k
	var n := clampi(int(ceil(dist / 1.3)), 8, 24)
	var out := PackedVector2Array()
	for i in n + 1:
		var t := float(i) / float(n)
		var u := 1.0 - t
		out.append(p0 * (u * u * u) + c1 * (3.0 * u * u * t) + c2 * (3.0 * u * t * t) + p3 * (t * t * t))
	return out


static func _end_dir(sg: TrafficGraph.Seg) -> Vector2:
	return (sg.pts[sg.pts.size() - 1] - sg.pts[sg.pts.size() - 2]).normalized()


static func _start_dir(sg: TrafficGraph.Seg) -> Vector2:
	return (sg.pts[1] - sg.pts[0]).normalized()


## Smallest radius of a line's bends (metres; 9999 = straight).
static func _min_radius(pts: PackedVector2Array) -> float:
	var best := 9999.0
	for i in range(1, pts.size() - 1):
		var a := pts[i] - pts[i - 1]
		var b := pts[i + 1] - pts[i]
		var la := a.length()
		var lb := b.length()
		if la < 0.05 or lb < 0.05:
			continue
		var ang := absf(a.angle_to(b))
		if ang > 0.002:
			best = minf(best, (la + lb) * 0.5 / ang)
	return best


static func _turn_of(d0: Vector2, d1: Vector2) -> int:
	var cr := d0.cross(d1)
	if cr > 0.35:
		return 1
	if cr < -0.35:
		return -1
	if d0.dot(d1) < 0.0:
		return 2
	return 0


## A junction curve from the end of lane a to the start of lane b along `curve` (heights: straight from end to end,
## or the ground's own height on a roundabout).
static func _add_curve(j: TrafficGraph.Junction, a: int, b: int, curve: PackedVector2Array, turn: int, limit: float, ground: bool = false) -> TrafficGraph.Seg:
	var la: TrafficGraph.Seg = TrafficGraph.segs[a]
	var lb: TrafficGraph.Seg = TrafficGraph.segs[b]
	var clean := PackedVector2Array()
	for p in curve:
		if clean.is_empty() or clean[clean.size() - 1].distance_to(p) > 0.05:
			clean.append(p)
	if clean.size() < 2:
		clean = PackedVector2Array([la.pts[la.pts.size() - 1], lb.pts[0]])
	clean[0] = la.pts[la.pts.size() - 1]
	clean[clean.size() - 1] = lb.pts[0]
	var y0 := la.ys[la.ys.size() - 1]
	var y1 := lb.ys[0]
	var ys := PackedFloat32Array()
	var total := 0.0
	var cum := PackedFloat32Array()
	for i in clean.size():
		cum.append(total)
		if i < clean.size() - 1:
			total += clean[i].distance_to(clean[i + 1])
	for i in clean.size():
		var f := cum[i] / maxf(total, 0.001)
		var y := lerpf(y0, y1, f)
		if ground:
			# the ground between the arms, eased into the lane heights at both ends
			var w := minf(1.0, minf(cum[i], total - cum[i]) / 2.0)
			y = lerpf(y, MapPlan.height(clean[i].x, clean[i].y), w)
		ys.append(y)
	var sg := _seg(clean, ys, 1)
	sg.node = j.id
	sg.turn = turn
	sg.limit = limit
	sg.nexts.append(b)
	la.nexts.append(sg.id)
	j.conns.append(sg.id)
	return sg


## The usual junction curve (straight on, left, right, or the half circle at a road end).
static func _conn(j: TrafficGraph.Junction, a: int, b: int) -> void:
	var la: TrafficGraph.Seg = TrafficGraph.segs[a]
	var lb: TrafficGraph.Seg = TrafficGraph.segs[b]
	var p0 := la.pts[la.pts.size() - 1]
	var d0 := _end_dir(la)
	var p3 := lb.pts[0]
	var d1 := _start_dir(lb)
	if b == TrafficGraph.twin(a):
		var c := (p0 + p3) * 0.5
		var right := (p0 - c).normalized()
		var half := p0.distance_to(c)
		var curve := PackedVector2Array()
		for k in 13:
			var ang := float(k) / 12.0 * PI
			curve.append(c + right * cos(ang) * half + d0 * sin(ang) * half * 1.6)
		_add_curve(j, a, b, curve, 2, 2.6)
		return
	var curve2 := _bez(p0, d0, p3, d1)
	var turn := _turn_of(d0, d1)
	var limit := minf(la.limit, lb.limit)
	if j.edges.size() <= 2:
		# a bend: as fast as its radius allows
		limit = minf(limit, clampf(sqrt(3.2 * _min_radius(curve2)), 4.5, 30.0))
	elif turn == 1:
		limit = clampf(sqrt(3.2 * _min_radius(curve2)), 4.5, 7.0)
	elif turn == -1:
		limit = clampf(sqrt(3.2 * _min_radius(curve2)), 5.5, 8.0)
	elif turn == 2:
		limit = 2.6
	_add_curve(j, a, b, curve2, turn, limit)


## The end of a cul-de-sac: in on the right, one sweep round the circle (counter-clockwise), out on the other lane.
static func _circle_conn(j: TrafficGraph.Junction, a: int, b: int) -> void:
	var la: TrafficGraph.Seg = TrafficGraph.segs[a]
	var lb: TrafficGraph.Seg = TrafficGraph.segs[b]
	var p0 := la.pts[la.pts.size() - 1]
	var u := _end_dir(la)                  # towards the circle
	var rgt := Vector2(-u.y, u.x)
	var p3 := lb.pts[0]
	var c := j.pos
	var a0 := deg_to_rad(-35.0)
	var a1 := deg_to_rad(215.0)
	var first := c + rgt * cos(a0) * CIRCLE_R + u * sin(a0) * CIRCLE_R
	var first_dir := (-rgt * sin(a0) + u * cos(a0)).normalized()
	var last := c + rgt * cos(a1) * CIRCLE_R + u * sin(a1) * CIRCLE_R
	var last_dir := (-rgt * sin(a1) + u * cos(a1)).normalized()
	var curve := _bez(p0, u, first, first_dir)
	var n := 28
	for k in range(1, n):
		var ang := lerpf(a0, a1, float(k) / float(n))
		curve.append(c + rgt * cos(ang) * CIRCLE_R + u * sin(ang) * CIRCLE_R)
	curve.append_array(_bez(last, last_dir, p3, _start_dir(lb)))
	_add_curve(j, a, b, curve, 2, 3.6)


## Who gives way and who stops at an ordinary junction, by its type in the plan.
static func _rules(j: TrafficGraph.Junction) -> void:
	if j.ins.size() < 3:
		return
	if j.kind == KIND_ALLWAY:
		for a in j.ins:
			(TrafficGraph.segs[a] as TrafficGraph.Seg).stop = true
		return
	# the through road: the two arms of the highest class that lie most in one line
	var best := -1.0
	var pa := -1
	var pb := -1
	for x in j.ins.size():
		for y in range(x + 1, j.ins.size()):
			var sa: TrafficGraph.Seg = TrafficGraph.segs[j.ins[x]]
			var sb: TrafficGraph.Seg = TrafficGraph.segs[j.ins[y]]
			var straight := -_end_dir(sa).dot(_end_dir(sb))     # 1 = exactly opposite
			var sc := float(sa.prio + sb.prio) * 10.0 + straight * 6.0 + (sa.limit + sb.limit) * 0.05
			if straight > 0.3 and sc > best:
				best = sc
				pa = j.ins[x]
				pb = j.ins[y]
	var top := 0
	for a in j.ins:
		top = maxi(top, (TrafficGraph.segs[a] as TrafficGraph.Seg).prio)
	for a in j.ins:
		var sg: TrafficGraph.Seg = TrafficGraph.segs[a]
		var side := sg.prio < top or (pa >= 0 and a != pa and a != pb)
		if not side:
			continue
		sg.minor = true
		if j.kind == KIND_STOP:
			sg.stop = true


## Which curves of a junction cannot be driven at the same time (they cross or join).
static func _conflicts(j: TrafficGraph.Junction) -> void:
	for x in j.conns.size():
		for y in range(x + 1, j.conns.size()):
			var sa: TrafficGraph.Seg = TrafficGraph.segs[j.conns[x]]
			var sb: TrafficGraph.Seg = TrafficGraph.segs[j.conns[y]]
			if TrafficGraph._curves_touch(sa.pts, sb.pts):
				sa.conflicts.append(sb.id)
				sb.conflicts.append(sa.id)


# ============================================================================================ roundabouts
static func _ring_pt(c: Vector2, ang: float) -> Vector2:
	return c + Vector2(cos(ang), sin(ang)) * RR


## Which way the traffic runs on the circle at angle `ang` (counter-clockwise seen from above = falling angle
## in x east / z south).
static func _ring_dir(ang: float) -> Vector2:
	return Vector2(sin(ang), -cos(ang))


## The circle from angle a0 down to a1 (a1 < a0), a point about every 1.2 m.
static func _arc(c: Vector2, a0: float, a1: float) -> PackedVector2Array:
	var n := maxi(2, int(ceil((a0 - a1) * RR / 1.2)))
	var out := PackedVector2Array()
	for k in n + 1:
		out.append(_ring_pt(c, lerpf(a0, a1, float(k) / float(n))))
	return out


static func _ring_lane(c: Vector2, a0: float, a1: float, rb: int) -> TrafficGraph.Seg:
	var pts := _arc(c, a0, a1)
	var ys := PackedFloat32Array()
	for p in pts:
		ys.append(MapPlan.height(p.x, p.y))
	var sg := _seg(pts, ys, 0)
	sg.limit = RING_V
	sg.prio = 3
	sg.width = 6.0
	sg.road = -1
	sg.rb = rb
	sg.off = 0.0
	return sg


## The ring lanes of one roundabout (lanes must all exist before any junction curve is made).
static func _ring_lanes(nid: int, arms_in: Array) -> Dictionary:
	var c := _npos(nid)
	var rb := TrafficGraph.rbs.size()
	var arms: Array = []     # {ang, lin, lout, h}
	for e: PEdge in arms_in:
		var at_a := e.a == nid
		var k := int(edge_of_plan[e.id])
		var d := _arm_dir(e, at_a, c)
		arms.append({"ang": atan2(d.y, d.x), "lin": 2 * k + (1 if at_a else 0), "lout": 2 * k + (0 if at_a else 1), "h": ACROSS * 0.5 / RR})
	arms.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["ang"]) > float(y["ang"]))
	var n := arms.size()
	# the angle from each arm on to the next one (the way the traffic runs)
	for i in n:
		var nx: Dictionary = arms[(i + 1) % n]
		var gap := fposmod(float(arms[i]["ang"]) - float(nx["ang"]), TAU)
		if n == 1 or gap < 0.001:
			gap = TAU
		arms[i]["gap"] = gap
	# two arms close together: their pieces of ring lane are shortened so a curve still fits between them
	for i in n:
		var prev: Dictionary = arms[(i + n - 1) % n]
		var lim := minf(float(arms[i]["gap"]), float(prev["gap"])) * 0.5 - 0.75 / RR
		arms[i]["h"] = clampf(float(arms[i]["h"]), 3.05 / RR, maxf(3.05 / RR, lim))
	# (packed arrays are values: filled here, put into the dictionary at the end)
	var r_lanes := PackedInt32Array()
	var r_ins := PackedInt32Array()
	var r_outs := PackedInt32Array()
	var ring: Dictionary = {"id": rb, "plan": nid, "pos": c, "arms": arms}
	for i in n:
		var a: Dictionary = arms[i]
		var across := _ring_lane(c, float(a["ang"]) + float(a["h"]), float(a["ang"]) - float(a["h"]), rb)
		a["across"] = across.id
		r_lanes.append(across.id)
		r_ins.append(int(a["lin"]))
		r_outs.append(int(a["lout"]))
		(TrafficGraph.segs[int(a["lin"])] as TrafficGraph.Seg).minor = true
		(TrafficGraph.segs[int(a["lin"])] as TrafficGraph.Seg).rb_in = rb
	# the long sides get a ring lane of their own
	for i in n:
		var a: Dictionary = arms[i]
		var nx: Dictionary = arms[(i + 1) % n]
		var s_ang := float(a["ang"]) - float(a["h"])
		var zone := float(a["gap"]) - float(a["h"]) - float(nx["h"])
		a["zone"] = zone
		a["gap_lane"] = -1
		if zone * RR >= 2.0 * ZONE_C + GAP_MIN:
			var g := _ring_lane(c, s_ang - ZONE_C / RR, s_ang - zone + ZONE_C / RR, rb)
			a["gap_lane"] = g.id
			r_lanes.append(g.id)
	ring["lanes"] = r_lanes
	ring["ins"] = r_ins
	ring["outs"] = r_outs
	TrafficGraph.rbs.append(ring)
	return ring


## The small junctions of one roundabout: between arm i and the next arm.
static func _ring_conns(ring: Dictionary) -> void:
	var c: Vector2 = ring["pos"]
	var arms: Array = ring["arms"]
	var n := arms.size()
	var segs := TrafficGraph.segs
	for i in n:
		var a: Dictionary = arms[i]
		var nx: Dictionary = arms[(i + 1) % n]
		var s_ang := float(a["ang"]) - float(a["h"])       # where arm i's piece of ring lane ends
		var zone := float(a["zone"])
		var t_ang := s_ang - zone                           # where the next arm's piece begins
		var lin := int(a["lin"])
		var lout := int(nx["lout"])
		var ring_in := int(a["across"])
		var ring_out := int(nx["across"])
		var e_in: Vector2 = (segs[lin] as TrafficGraph.Seg).pts[(segs[lin] as TrafficGraph.Seg).pts.size() - 1]
		var e_in_d := _end_dir(segs[lin])
		var e_out: Vector2 = (segs[lout] as TrafficGraph.Seg).pts[0]
		var e_out_d := _start_dir(segs[lout])
		var cz := ZONE_C / RR
		var gap_lane := int(a["gap_lane"])
		if gap_lane >= 0:
			# joining junction, ring lane, leaving junction
			var jm := _ring_junction(_ring_pt(c, s_ang - cz * 0.5), int(ring["id"]), int(ring["plan"]))
			_wire(jm, [ring_in, lin], [gap_lane])
			_add_curve(jm, ring_in, gap_lane, _arc(c, s_ang, s_ang - cz), 0, RING_V, true)
			_add_curve(jm, lin, gap_lane, _bez(e_in, e_in_d, _ring_pt(c, s_ang - cz), _ring_dir(s_ang - cz)), 0, 5.5, true)
			var jd := _ring_junction(_ring_pt(c, t_ang + cz * 0.5), int(ring["id"]), int(ring["plan"]))
			_wire(jd, [gap_lane], [ring_out, lout])
			_add_curve(jd, gap_lane, ring_out, _arc(c, t_ang + cz, t_ang), 0, RING_V, true)
			_add_curve(jd, gap_lane, lout, _bez(_ring_pt(c, t_ang + cz), _ring_dir(t_ang + cz), e_out, e_out_d), 1, 6.0, true)
			continue
		var jz := _ring_junction(_ring_pt(c, s_ang - zone * 0.5), int(ring["id"]), int(ring["plan"]))
		_wire(jz, [ring_in, lin], [ring_out, lout])
		var long_zone := zone * RR > 2.0 * ZONE_C
		# round the circle
		_add_curve(jz, ring_in, ring_out, _arc(c, s_ang, t_ang), 0, RING_V, true)
		# off the circle into the next arm
		var leave := PackedVector2Array()
		if long_zone:
			leave = _arc(c, s_ang, t_ang + cz)
			leave.append_array(_bez(_ring_pt(c, t_ang + cz), _ring_dir(t_ang + cz), e_out, e_out_d))
		else:
			leave = _bez(_ring_pt(c, s_ang), _ring_dir(s_ang), e_out, e_out_d)
		_add_curve(jz, ring_in, lout, leave, 1, 6.0, true)
		# from the arm onto the circle
		var join := PackedVector2Array()
		if long_zone:
			join = _bez(e_in, e_in_d, _ring_pt(c, s_ang - cz), _ring_dir(s_ang - cz))
			join.append_array(_arc(c, s_ang - cz, t_ang))
		else:
			join = _bez(e_in, e_in_d, _ring_pt(c, t_ang), _ring_dir(t_ang))
		_add_curve(jz, lin, ring_out, join, 0, 5.5, true)
		# from the arm straight into the next arm (the first exit): touches the circle half way
		var mid := s_ang - zone * 0.5
		var slip := _bez(e_in, e_in_d, _ring_pt(c, mid), _ring_dir(mid))
		slip.append_array(_bez(_ring_pt(c, mid), _ring_dir(mid), e_out, e_out_d))
		_add_curve(jz, lin, lout, slip, 1, clampf(sqrt(3.2 * _min_radius(slip)), 3.6, 6.0), true)


static func _ring_junction(pos: Vector2, rb: int, plan: int) -> TrafficGraph.Junction:
	var j := _junction(pos, KIND_RING, plan)
	j.rb = rb
	j.edges = PackedInt32Array([-1, -1, -1])   # (counts as a real junction: right of way is decided here)
	return j


static func _wire(j: TrafficGraph.Junction, ins: Array, outs: Array) -> void:
	for l: int in ins:
		j.ins.append(l)
		(TrafficGraph.segs[l] as TrafficGraph.Seg).node = j.id
	for l: int in outs:
		j.outs.append(l)
		(TrafficGraph.segs[l] as TrafficGraph.Seg).from_node = j.id


# ============================================================================================ lookups
## The junction made for a plan node (-1 if it carries no traffic). A roundabout answers with its first piece.
static func junction_of(plan_node: int) -> int:
	for j in TrafficGraph.nodes:
		if (j as TrafficGraph.Junction).plan == plan_node:
			return (j as TrafficGraph.Junction).id
	return -1


## The lane (a -> b when fwd) of a plan road piece, or -1.
static func lane_of(plan_edge: int, fwd: bool) -> int:
	var k := int(edge_of_plan.get(plan_edge, -1))
	if k < 0:
		return -1
	return 2 * k + (0 if fwd else 1)


## Rule checks on the finished graph (empty = pass): every lane has a way in and a way out, every curve starts and
## ends on its lanes, nothing is shorter than a car where a car has to wait, roundabouts run one way.
static func selftest() -> Array:
	var bad: Array = []
	var segs := TrafficGraph.segs
	if TrafficGraph.lanes < 300 or TrafficGraph.nodes.size() < 100:
		return ["plan lanes: too few lanes or junctions (%d, %d)" % [TrafficGraph.lanes, TrafficGraph.nodes.size()]]
	var fed: Dictionary = {}
	for l in TrafficGraph.lanes:
		var sg: TrafficGraph.Seg = segs[l]
		if sg.nexts.is_empty():
			bad.append("plan lanes: lane %d has no way out" % l)
		if sg.nexts.size() > 3:
			bad.append("plan lanes: lane %d has more than three ways out (the network message carries three)" % l)
		if sg.length < 6.0:
			bad.append("plan lanes: lane %d is only %.1f m long" % [l, sg.length])
		if sg.length > 1300.0:
			bad.append("plan lanes: lane %d is %.0f m long (the network message carries 1310 m)" % [l, sg.length])
		if sg.node < 0 or sg.from_node < 0:
			bad.append("plan lanes: lane %d is not joined at both ends" % l)
		for c in sg.nexts:
			var cn: TrafficGraph.Seg = segs[c]
			var ol: TrafficGraph.Seg = segs[cn.nexts[0]]
			fed[ol.id] = true
			if cn.pts[0].distance_to(sg.pts[sg.pts.size() - 1]) > 0.05 or cn.pts[cn.pts.size() - 1].distance_to(ol.pts[0]) > 0.05:
				bad.append("plan lanes: curve %d does not start and end on its lanes" % c)
			if cn.length < 0.3:
				bad.append("plan lanes: curve %d has no length" % c)
	for l in TrafficGraph.lanes:
		if not fed.has(l):
			bad.append("plan lanes: no way into lane %d" % l)
	for l in TrafficGraph.oneway_from:
		var sg2: TrafficGraph.Seg = segs[l]
		var tw: TrafficGraph.Seg = segs[l ^ 1]
		var p := TrafficGraph.pos(l, sg2.length * 0.5)
		var d := TrafficGraph.dir(l, sg2.length * 0.5)
		var q := TrafficGraph.pos(tw.id, tw.length * 0.5)
		if (q - p).dot(Vector3(-d.z, 0.0, d.x)) > -1.0:
			bad.append("plan lanes: lane %d does not drive on the right" % l)
	for ring: Dictionary in TrafficGraph.rbs:
		var c: Vector2 = ring["pos"]
		for l in (ring["lanes"] as PackedInt32Array):
			var sg3: TrafficGraph.Seg = segs[l]
			var a := sg3.pts[0] - c
			var b := sg3.pts[sg3.pts.size() - 1] - c
			if a.cross(b) >= 0.0 or absf(a.length() - RR) > 0.1:
				bad.append("plan lanes: ring lane %d does not run counter-clockwise on its circle" % l)
	if bad.size() > 12:
		bad.resize(12)
	return bad
