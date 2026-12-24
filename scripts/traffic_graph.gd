class_name TrafficGraph
extends RefCounted
## Lane graph for the town traffic, built from the same roads the map draws.
## Roads are cut where they cross: every crossing is a junction, every piece of road between two
## junctions has one lane each way (right-hand traffic). Inside a junction a short curve joins every
## way in to every way out (straight / left / right; a turn-around only at dead ends).
## Each junction also knows which of its curves cross each other: that is what right of way is
## decided with (see Junction).  Everything here is deterministic: every peer builds the same graph.

const LANE := 2.4          # lane centre, metres right of the road centre line
const JR := 7.0            # stop line: this far before the junction centre
const END_TRIM := 2.0      # lanes stop this far before a dead end
const EXT := 6.0           # road ends are stretched this far when looking for the road they join
const STUB := 20.0         # leftover road shorter than this past the last junction is dropped
const CONFLICT_DIST := 3.0 # two junction curves closer than this cannot be driven at the same time


class Seg extends RefCounted:
	var id := 0
	var kind := 0                        # 0 = lane, 1 = curve through a junction
	var pts := PackedVector2Array()
	var cum := PackedFloat32Array()
	var ys := PackedFloat32Array()
	var length := 0.0
	var limit := 12.0                    # speed limit (m/s)
	var node := -1                       # lane: junction at its far end; curve: the junction it crosses
	var from_node := -1                  # lane: junction at its start
	var nexts := PackedInt32Array()      # lane: curves leaving its end; curve: [the lane it joins]
	var turn := 0                        # curve: 0 straight, -1 left, 1 right, 2 turn-around
	var conflicts := PackedInt32Array()  # curve: curves of the same junction that cross or join it
	var prio := 1                        # lane: road class (2 main road, 1 street, 0 dirt)
	var road := -1                       # lane: which road it belongs to
	var minor := false                   # lane: gives way at its far junction (side road)
	var lift := 0.085                    # how far the road surface is laid above the terrain here (MapBuilder._build_roads)
	var width := 8.0                     # lane: width of the whole road (both lanes) in metres
	var cars: Array = []                 # cars on it, front car first (runtime)
	# --- mape seat --- the new map (lanes made from the plan, scripts/mapplan/plan_lanes.gd)
	var off := 2.4                       # lane: metres right of the road's centre line at its far end
	var stop := false                    # lane: a stop sign at its far end (stand still first, then take your turn)
	var rb := -1                         # lane: a piece of the one-way circle of this roundabout (TrafficGraph.rbs)
	var rb_in := -1                      # lane: the arm that leads into this roundabout
	var fwd := true                      # lane: runs from node a to node b of its plan road piece
	var caps := PackedFloat32Array()     # lane: the fastest a car may go at each point (bends); empty = the limit everywhere
	# --- end mape seat ---


## One crossing. Cars ask for a curve; a car gets it when no car that already has the junction
## uses a crossing curve. First come, first served.
class Junction extends RefCounted:
	var id := 0
	var pos := Vector2.ZERO
	var edges := PackedInt32Array()
	var ins := PackedInt32Array()
	var outs := PackedInt32Array()
	var conns := PackedInt32Array()
	var hold_who: Array = []
	var hold_conn := PackedInt32Array()
	var wait_who: Array = []
	var wait_conn := PackedInt32Array()
	# --- mape seat --- the new map
	var kind := 0                        # PlanLanes.KIND_*: light, stop, all-way stop, give way, roundabout piece, turning circle ...
	var plan := -1                       # the plan's node this junction was made from
	var rb := -1                         # the roundabout it is a piece of
	# --- end mape seat ---

	func request(who: Variant, conn: int) -> void:
		if wait_who.has(who) or hold_who.has(who):
			return
		wait_who.append(who)
		wait_conn.append(conn)

	func cancel(who: Variant) -> void:
		var i := wait_who.find(who)
		if i >= 0:
			wait_who.remove_at(i)
			wait_conn.remove_at(i)

	func release(who: Variant) -> void:
		var i := hold_who.find(who)
		if i >= 0:
			hold_who.remove_at(i)
			hold_conn.remove_at(i)

	func holds(who: Variant) -> bool:
		return hold_who.has(who)

	## A waiting car changed its mind about where to go: it keeps its place in the queue.
	func change(who: Variant, conn: int) -> void:
		var i := wait_who.find(who)
		if i >= 0:
			wait_conn[i] = conn

	## How many cars that have the junction are heading for the lane curve `conn` joins.
	func pending_into(conn: int) -> int:
		var out: int = TrafficGraph.segs[conn].nexts[0]
		var n := 0
		for h in hold_conn:
			if TrafficGraph.segs[h].nexts[0] == out:
				n += 1
		return n

	## Hand the junction to everyone who can go now, in arrival order. `room` (optional) is asked
	## "is there space for this car beyond the junction?" - a car without space keeps its place in
	## the queue but does not hold the others up. Returns who was let in.
	func grant_pass(room: Callable = Callable()) -> Array:
		var granted: Array = []
		var blocked := PackedInt32Array()
		var i := 0
		while i < wait_who.size():
			var c := wait_conn[i]
			if room.is_valid() and not room.call(wait_who[i], c):
				i += 1
				continue
			var ok := true
			for h in hold_conn:
				if TrafficGraph.conflict(h, c):
					ok = false
					break
			if ok:
				for b in blocked:
					if TrafficGraph.conflict(b, c):
						ok = false
						break
			if ok:
				granted.append(wait_who[i])
				hold_who.append(wait_who[i])
				hold_conn.append(c)
				wait_who.remove_at(i)
				wait_conn.remove_at(i)
			else:
				blocked.append(c)
				i += 1
		return granted

	func clear() -> void:
		hold_who.clear()
		hold_conn.clear()
		wait_who.clear()
		wait_conn.clear()


static var segs: Array = []      # Seg; lanes first (lane 2k and 2k+1 are the two directions of one road piece)
static var nodes: Array = []     # Junction
static var lanes := 0
static var lane_len := 0.0
static var lane_starts := PackedFloat32Array()   # running total of lane lengths (for picking a random spot)


static func conflict(a: int, b: int) -> bool:
	return a != b and (segs[a] as Seg).conflicts.has(b)


static func twin(lane: int) -> int:
	return lane ^ 1 if lane < oneway_from else -1


# --- mape seat --- the new map: lanes from `oneway_from` on are one-way (the circles of the roundabouts) and have
# no twin; `rbs` lists the roundabouts {id, plan, pos, arms, ins (lanes leading in), outs (lanes leading out), lanes}.
static var oneway_from := 1 << 30
static var rbs: Array = []
static var plan_graph := false       # the lanes standing now were made from the plan
# --- end mape seat ---


# Host only: 1 = no car may use this lane (something solid stands on it, or it only leads to such a lane).
static var closed := PackedByteArray()


static func is_closed(lane: int) -> bool:
	return lane >= 0 and lane < closed.size() and closed[lane] != 0


# Host only: junction curves that pass through something solid (a sign post on the corner).
static var closed_conns: Dictionary = {}


## May a car take junction curve `conn`? (the curve itself and the lane it leads into are open)
static func conn_open(conn: int) -> bool:
	return not closed_conns.has(conn) and not is_closed(int((segs[conn] as Seg).nexts[0]))


## Close these lanes, plus every lane that would only lead into closed ones (so nobody gets trapped).
## Returns how many lanes are closed now. close_lanes([]) opens everything again.
static func close_lanes(blocked: Array, blocked_conns: Array = []) -> int:
	closed_conns.clear()
	for c in blocked_conns:
		closed_conns[int(c)] = true
	closed = PackedByteArray()
	closed.resize(lanes)
	closed.fill(0)
	for b in blocked:
		var l := int(b)
		if l >= 0 and l < lanes:
			closed[l] = 1
	var changed := true
	while changed:
		changed = false
		for l in lanes:
			if closed[l] != 0:
				continue
			var way_out := false
			for c in (segs[l] as Seg).nexts:
				if closed[int((segs[c] as Seg).nexts[0])] == 0 and not closed_conns.has(c):
					way_out = true
					break
			if not way_out:
				closed[l] = 1
				changed = true
	var n := 0
	for l in lanes:
		n += closed[l]
	return n


# ======================================================================== building
static func build() -> void:
	closed = PackedByteArray()
	closed_conns.clear()
	# --- mape seat --- the new map: the lanes come out of the plan (scripts/mapplan/plan_lanes.gd; it keeps the
	# lanes it made last time, the plan never changes while the game runs)
	if MapPlan.on():
		(load("res://scripts/mapplan/plan_lanes.gd") as GDScript).call("build")
		return
	plan_graph = false
	oneway_from = 1 << 30
	rbs.clear()
	# --- end mape seat ---
	segs.clear()
	nodes.clear()
	var roads := _roads()
	var cuts: Array = []
	for i in roads.size():
		cuts.append([])
	for i in roads.size():
		for j in range(i + 1, roads.size()):
			_intersect(roads[i], roads[j], cuts[i], cuts[j])
	# --- road pieces between crossings
	var edges: Array = []   # {a, b, pts, road, speed, prio}
	for i in roads.size():
		var rd: Dictionary = roads[i]
		var cl: Array = cuts[i]
		cl.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
		var merged: Array = []
		for c in cl:
			if merged.is_empty() or float(c[0]) - float(merged[-1][0]) > 3.0:
				merged.append(c)
		var total: float = rd.total
		var pts: PackedVector2Array = rd.pts
		if bool(rd.closed):
			if merged.size() > 1 and total - float(merged[-1][0]) + float(merged[0][0]) < 3.0:
				merged.pop_back()
			for k in merged.size():
				var a: Array = merged[k]
				var b: Array = merged[(k + 1) % merged.size()]
				var d1: float = b[0]
				if k == merged.size() - 1:
					d1 += total
				_add_edge(edges, i, rd, _sub_poly(rd, float(a[0]), d1, a[1], b[1]))
		else:
			if merged.is_empty() or float(merged[0][0]) > STUB:
				merged.push_front([0.0, pts[0]])
			if float(merged[-1][0]) < total - STUB:
				merged.append([total, pts[pts.size() - 1]])
			for k in merged.size() - 1:
				var a: Array = merged[k]
				var b: Array = merged[k + 1]
				_add_edge(edges, i, rd, _sub_poly(rd, float(a[0]), float(b[0]), a[1], b[1]))
	# --- two lanes per road piece
	for e in edges.size():
		var ed: Dictionary = edges[e]
		var c: PackedVector2Array = ed.pts
		var rev := PackedVector2Array()
		for k in range(c.size() - 1, -1, -1):
			rev.append(c[k])
		_add_lane(c, int(ed.a), int(ed.b), ed)
		_add_lane(rev, int(ed.b), int(ed.a), ed)
	lanes = segs.size()
	lane_len = 0.0
	lane_starts.clear()
	for l in lanes:
		lane_starts.append(lane_len)
		lane_len += (segs[l] as Seg).length
	# --- curves through the junctions
	for n in nodes.size():
		var j: Junction = nodes[n]
		for a in j.ins:
			for b in j.outs:
				if b == twin(a) and j.edges.size() > 1:
					continue
				_add_conn(j, a, b)
		for x in j.conns.size():
			for y in range(x + 1, j.conns.size()):
				var sa: Seg = segs[j.conns[x]]
				var sb: Seg = segs[j.conns[y]]
				if _curves_touch(sa.pts, sb.pts):
					sa.conflicts.append(sb.id)
					sb.conflicts.append(sa.id)
		# who gives way: side roads (lower class, or a road that ends here at a through road)
		var maxp := 0
		var road_count: Dictionary = {}
		for a in j.ins:
			var la: Seg = segs[a]
			maxp = maxi(maxp, la.prio)
			road_count[la.road] = int(road_count.get(la.road, 0)) + 1
		if j.ins.size() > 2:
			for a in j.ins:
				var la: Seg = segs[a]
				if la.prio < maxp:
					la.minor = true
				elif int(road_count[la.road]) < 2:
					for b in j.ins:
						var lb: Seg = segs[b]
						if lb.road != la.road and int(road_count[lb.road]) >= 2 and lb.prio >= la.prio:
							la.minor = true
	print("[traffic] lane graph: %d junctions, %d lanes (%.0f m), %d junction curves" % [nodes.size(), lanes, lane_len, segs.size() - lanes])


## The map's side roads. Uses MapBuilder.side_roads() when the map has it (the fixed list plus the
## roads the feature seats add through the plug-in board), the fixed list otherwise.
static func side_roads() -> Array:
	if map_has("side_roads"):
		var more: Variant = (load("res://scripts/map_builder.gd") as Script).call("side_roads")
		if more is Array and not (more as Array).is_empty():
			return more
	return MapBuilder.SIDE_ROADS


static func map_has(fn: String) -> bool:
	for m in (load("res://scripts/map_builder.gd") as Script).get_script_method_list():
		if String(m.get("name", "")) == fn:
			return true
	return false


## The drivable roads as centre lines: main street, the loop, paved side roads, long dirt roads.
static func _roads() -> Array:
	var out: Array = []
	out.append(_road([Vector2(MapBuilder.MAIN_FROM + 6.0, 0), Vector2(MapBuilder.MAIN_TO - 4.0, 0)], false, 13.0, 2, MapBuilder.ROAD_W))
	var loop: Array = []
	for i in 128:
		loop.append(MapBuilder.loop_point(float(i) / 128.0 * TAU))
	out.append(_road(loop, true, 12.5, 2, MapBuilder.ROAD_W))
	var sides: Array = []
	for sr in side_roads():
		var pts: Array = (sr[0] as Array).duplicate()
		var surf: String = sr[2]
		var length := 0.0
		for i in pts.size() - 1:
			length += (pts[i] as Vector2).distance_to(pts[i + 1])
		var w := float(sr[1])
		if surf == "asphalt" and length >= 40.0 and w >= 6.5 and w <= 12.5:
			# (narrower: service and staging lanes; wider: the drag strip - no town traffic there)
			sides.append([pts, 12.5 if length > 250.0 else 9.0, 1, w])
		elif surf == "dirt" and length >= 200.0:
			sides.append([pts, 8.0, 0, float(sr[1])])
	# two roads that meet end to end in a straight line are one road
	var merged := true
	while merged:
		merged = false
		for i in sides.size():
			for j in sides.size():
				if i == j or int(sides[i][2]) != int(sides[j][2]):
					continue
				var a: Array = sides[i][0]
				var b: Array = sides[j][0]
				var aa: Array = []
				if (a[a.size() - 1] as Vector2).distance_to(b[0]) < 1.0:
					aa = a
				elif (a[0] as Vector2).distance_to(b[0]) < 1.0:
					aa = a.duplicate()
					aa.reverse()
				else:
					continue
				var da := ((aa[aa.size() - 1] as Vector2) - (aa[aa.size() - 2] as Vector2)).normalized()
				var db := ((b[1] as Vector2) - (b[0] as Vector2)).normalized()
				if da.dot(db) < 0.95:
					continue
				var joined: Array = aa + b.slice(1)
				sides[i] = [joined, maxf(float(sides[i][1]), float(sides[j][1])), sides[i][2], maxf(float(sides[i][3]), float(sides[j][3]))]
				sides.remove_at(j)
				merged = true
				break
			if merged:
				break
	for s in sides:
		out.append(_road(s[0], false, float(s[1]), int(s[2]), float(s[3])))
	return out


static func _road(pts_in: Array, closed: bool, speed: float, prio: int, width: float = 8.0) -> Dictionary:
	var pts := PackedVector2Array()
	for p in pts_in:
		pts.append(p)
	var cum := PackedFloat32Array()
	var total := 0.0
	for i in pts.size():
		cum.append(total)
		if i < pts.size() - 1:
			total += pts[i].distance_to(pts[i + 1])
		elif closed:
			total += pts[i].distance_to(pts[0])
	return {"pts": pts, "cum": cum, "total": total, "closed": closed, "speed": speed, "prio": prio, "width": width}


## Where two roads cross (road ends are stretched a little so a side street reaches the road it joins).
static func _intersect(ra: Dictionary, rb: Dictionary, ca: Array, cb: Array) -> void:
	var na := _seg_count(ra)
	var nb := _seg_count(rb)
	for i in na:
		var a := _ext_seg(ra, i)
		for k in nb:
			var b := _ext_seg(rb, k)
			var r: Vector2 = a[1] - a[0]
			var s: Vector2 = b[1] - b[0]
			var rxs := r.cross(s)
			if absf(rxs) < 0.0001:
				continue
			var qp: Vector2 = b[0] - a[0]
			var t := qp.cross(s) / rxs
			var u := qp.cross(r) / rxs
			if t < 0.0 or t > 1.0 or u < 0.0 or u > 1.0:
				continue
			var hit: Vector2 = a[0] + r * t
			ca.append([float(a[2]) + t * r.length(), hit])
			cb.append([float(b[2]) + u * s.length(), hit])


static func _seg_count(rd: Dictionary) -> int:
	var n: int = (rd.pts as PackedVector2Array).size()
	return n if bool(rd.closed) else n - 1


## Segment i of a road as [from, to, distance of `from` along the road]; the first and last segment
## of an open road are stretched by EXT.
static func _ext_seg(rd: Dictionary, i: int) -> Array:
	var pts: PackedVector2Array = rd.pts
	var cum: PackedFloat32Array = rd.cum
	var n := pts.size()
	var a := pts[i]
	var b := pts[(i + 1) % n]
	var d0 := cum[i]
	if not bool(rd.closed):
		var dir := (b - a).normalized()
		if i == 0:
			a -= dir * EXT
			d0 -= EXT
		if i == n - 2:
			b += dir * EXT
	return [a, b, d0]


## The road's centre line from distance d0 to d1, starting and ending exactly on the crossings.
static func _sub_poly(rd: Dictionary, d0: float, d1: float, p0: Vector2, p1: Vector2) -> PackedVector2Array:
	var pts: PackedVector2Array = rd.pts
	var cum: PackedFloat32Array = rd.cum
	var total: float = rd.total
	var out := PackedVector2Array([p0])
	var n := pts.size()
	var laps := 2 if bool(rd.closed) else 1
	for lap in laps:
		for i in n:
			var d := cum[i] + total * float(lap)
			if d > d0 + 0.5 and d < d1 - 0.5:
				out.append(pts[i])
	out.append(p1)
	return out


static func _node_at(p: Vector2) -> int:
	for n in nodes.size():
		if ((nodes[n] as Junction).pos).distance_to(p) < 6.0:
			return n
	var j := Junction.new()
	j.id = nodes.size()
	j.pos = p
	nodes.append(j)
	return j.id


static func _add_edge(edges: Array, road: int, rd: Dictionary, poly: PackedVector2Array) -> void:
	var a := _node_at(poly[0])
	var b := _node_at(poly[poly.size() - 1])
	if a == b:
		return
	poly[0] = (nodes[a] as Junction).pos
	poly[poly.size() - 1] = (nodes[b] as Junction).pos
	var e := edges.size()
	edges.append({"a": a, "b": b, "pts": poly, "road": road, "speed": rd.speed, "prio": rd.prio, "width": rd.width})
	(nodes[a] as Junction).edges.append(e)
	(nodes[b] as Junction).edges.append(e)


## One direction of a road piece: its centre line cut back from both junctions, then moved LANE to
## the right. (Called once per direction, after every road piece is known.)
static func _add_lane(centre: PackedVector2Array, from: int, to: int, ed: Dictionary) -> void:
	var ja: Junction = nodes[from]
	var jb: Junction = nodes[to]
	var cum := PackedFloat32Array()
	var total := 0.0
	for i in centre.size():
		cum.append(total)
		if i < centre.size() - 1:
			total += centre[i].distance_to(centre[i + 1])
	var ta := END_TRIM if ja.edges.size() == 1 else JR
	var tb := END_TRIM if jb.edges.size() == 1 else JR
	if total < ta + tb + 5.0:
		var f := maxf(0.1, (total - 5.0) / (ta + tb))
		ta *= f
		tb *= f
	# cut back + put a point at least every 4 m (so heights follow the ground: tyres stay on the road on
	# hills, ramps and bridges)
	var line := PackedVector2Array()
	var d := ta
	var end := total - tb
	var steps := maxi(1, int(ceil((end - d) / 4.0)))
	var marks := PackedFloat32Array()
	for k in steps + 1:
		marks.append(d + (end - d) * float(k) / float(steps))
	for i in range(1, centre.size() - 1):
		if cum[i] > d + 1.0 and cum[i] < end - 1.0:
			marks.append(cum[i])
	marks.sort()
	for m in marks:
		var i := clampi(cum.bsearch(m, true) - 1, 0, centre.size() - 2)
		var seg := cum[i + 1] - cum[i]
		line.append(centre[i].lerp(centre[i + 1], (m - cum[i]) / seg if seg > 0.001 else 0.0))
	var lane := PackedVector2Array()
	for i in line.size():
		var a := line[maxi(i - 1, 0)]
		var b := line[mini(i + 1, line.size() - 1)]
		var fw := (b - a).normalized()
		lane.append(line[i] + Vector2(-fw.y, fw.x) * LANE)
	var sg := _new_seg(lane)
	sg.kind = 0
	sg.limit = float(ed.speed)
	sg.prio = int(ed.prio)
	sg.width = float(ed.width)
	sg.road = int(ed.road)
	sg.lift = 0.075 if sg.road == 0 else (0.07 if sg.road == 1 else 0.085)  # main street / ring road / side roads
	sg.from_node = from
	sg.node = to
	ja.outs.append(sg.id)
	jb.ins.append(sg.id)


## `y0`/`y1`: known heights of the two ends (junction curves: no need to ask the terrain again).
static func _new_seg(pts: PackedVector2Array, y0: float = NAN, y1: float = NAN) -> Seg:
	var sg := Seg.new()
	sg.id = segs.size()
	sg.pts = pts
	var total := 0.0
	for i in pts.size():
		sg.cum.append(total)
		if is_nan(y0):
			sg.ys.append(MapBuilder.height(pts[i].x, pts[i].y))  # height() is not cheap: cached here
		else:
			sg.ys.append(lerpf(y0, y1, float(i) / float(maxi(1, pts.size() - 1))))
		if i < pts.size() - 1:
			total += pts[i].distance_to(pts[i + 1])
	sg.length = total
	segs.append(sg)
	return sg


static func _add_conn(j: Junction, a: int, b: int) -> void:
	var la: Seg = segs[a]
	var lb: Seg = segs[b]
	var p0 := la.pts[la.pts.size() - 1]
	var d0 := (p0 - la.pts[la.pts.size() - 2]).normalized()
	var p3 := lb.pts[0]
	var d1 := (lb.pts[1] - p3).normalized()
	var curve := PackedVector2Array()
	var turn := 0
	if b == twin(a):
		# dead end: half circle from our lane to the lane coming back
		turn = 2
		var c := (p0 + p3) * 0.5
		var right := (p0 - c).normalized()
		var half := p0.distance_to(c)
		for k in 9:
			var ang := float(k) / 8.0 * PI
			curve.append(c + right * cos(ang) * half + d0 * sin(ang) * half * 1.6)
	else:
		var k := p0.distance_to(p3) * 0.39
		var c1 := p0 + d0 * k
		var c2 := p3 - d1 * k
		for i in 11:
			var t := float(i) / 10.0
			var u := 1.0 - t
			curve.append(p0 * (u * u * u) + c1 * (3.0 * u * u * t) + c2 * (3.0 * u * t * t) + p3 * (t * t * t))
		var cr := d0.cross(d1)
		if cr > 0.35:
			turn = 1
		elif cr < -0.35:
			turn = -1
		elif d0.dot(d1) < 0.0:
			turn = 2
	var sg := _new_seg(curve, la.ys[la.ys.size() - 1], lb.ys[0])
	sg.kind = 1
	sg.node = j.id
	sg.turn = turn
	sg.nexts.append(b)
	match turn:
		0: sg.limit = minf(la.limit, lb.limit)
		1: sg.limit = 4.5
		-1: sg.limit = 5.5
		_: sg.limit = 2.6
	la.nexts.append(sg.id)
	j.conns.append(sg.id)


static func _curves_touch(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	var lim := CONFLICT_DIST * CONFLICT_DIST
	for p in a:
		for q in b:
			if p.distance_squared_to(q) < lim:
				return true
	return false


# ======================================================================== lookups
## Point at distance s along a lane or junction curve: (x, height, z).
static func pos(seg: int, s: float) -> Vector3:
	var sg: Seg = segs[seg]
	var cum := sg.cum
	var pts := sg.pts
	s = clampf(s, 0.0, sg.length)
	var i := clampi(cum.bsearch(s, true) - 1, 0, pts.size() - 2)
	var d := cum[i + 1] - cum[i]
	var f := (s - cum[i]) / d if d > 0.001 else 0.0
	var p := pts[i].lerp(pts[i + 1], f)
	return Vector3(p.x, lerpf(sg.ys[i], sg.ys[i + 1], f), p.y)


## Direction of travel there (flat, unit length).
static func dir(seg: int, s: float) -> Vector3:
	var sg: Seg = segs[seg]
	var i := clampi(sg.cum.bsearch(clampf(s, 0.0, sg.length), true) - 1, 0, sg.pts.size() - 2)
	var d := (sg.pts[i + 1] - sg.pts[i]).normalized()
	return Vector3(d.x, 0.0, d.y)


## Lane + distance for a spot `d` metres into the whole lane network (0..lane_len).
static func lane_at(d: float) -> Array:
	var l := clampi(lane_starts.bsearch(d, true) - 1, 0, lanes - 1)
	return [l, d - lane_starts[l]]


## The junction nearest to a place (for the screenshot camera and tests).
static func busiest_junction() -> int:
	var best := 0
	var score := -1.0
	for n in nodes.size():
		var j: Junction = nodes[n]
		var sc := float(j.ins.size() * 10) - j.pos.distance_to(Vector2(176, 0)) * 0.05
		if sc > score:
			score = sc
			best = n
	return best
