class_name NavGraph
extends RefCounted
## Road graph + shortest routes for the guidance (minimap line, arrow). Pure functions over the real
## roads: the ring road ellipse, the main road and every row of MapBuilder.side_roads() (this includes
## the roads the feature seats add through the plug-in board). Nodes sit at road ends and crossings.
## Everything is in map metres as Vector2(x, z).

const RING_SEGS := 96
const JOIN := 9.0    ## a road end this close to another road is joined to it (the asphalt overlaps)
const MERGE := 2.0   ## points closer than this are one crossing
const _TS := 900001
const _TD := 900002

static var _astar: AStar2D = null
static var _edges: Array = []                 # rows [a_id, b_id]
static var _pts := PackedVector2Array()       # node id -> position
static var _sig := -1


## Every straight road piece: rows [a, b, kind] (kind 0 = ring road, 1 = main road, 2 = side road).
static func segments() -> Array:
	var out: Array = []
	for i in RING_SEGS:
		out.append([MapBuilder.loop_point(float(i) / RING_SEGS * TAU), MapBuilder.loop_point(float(i + 1) / RING_SEGS * TAU), 0])
	out.append([Vector2(MapBuilder.MAIN_FROM, 0), Vector2(MapBuilder.MAIN_TO, 0), 1])
	for sr: Array in MapBuilder.side_roads():
		var pts: Array = sr[0]
		for i in pts.size() - 1:
			if (pts[i] as Vector2).distance_to(pts[i + 1]) > 0.5:
				out.append([pts[i], pts[i + 1], 2])
	return out


static func ensure() -> void:
	var sig := MapBuilder.side_roads().size()
	if _astar != null and sig == _sig:
		return
	_sig = sig
	var segs := segments()
	var splits: Array = []
	for s in segs:
		splits.append([0.0, 1.0])
	var links: Array = []
	for i in segs.size():
		var a: Vector2 = segs[i][0]
		var b: Vector2 = segs[i][1]
		var r := b - a
		for j in range(i + 1, segs.size()):
			if segs[i][2] == 0 and segs[j][2] == 0:
				continue
			var c: Vector2 = segs[j][0]
			var d: Vector2 = segs[j][1]
			if maxf(a.x, b.x) + JOIN < minf(c.x, d.x) or maxf(c.x, d.x) + JOIN < minf(a.x, b.x) or maxf(a.y, b.y) + JOIN < minf(c.y, d.y) or maxf(c.y, d.y) + JOIN < minf(a.y, b.y):
				continue
			var s := d - c
			var den := r.cross(s)
			var hit := false
			if absf(den) > 0.001:
				var t := (c - a).cross(s) / den
				var u := (c - a).cross(r) / den
				var et := 1.0 / r.length()
				var eu := 1.0 / s.length()
				if t > -et and t < 1.0 + et and u > -eu and u < 1.0 + eu:
					(splits[i] as Array).append(clampf(t, 0.0, 1.0))
					(splits[j] as Array).append(clampf(u, 0.0, 1.0))
					hit = true
			if not hit:
				_join(a, c, d, splits[j], links)
				_join(b, c, d, splits[j], links)
				_join(c, a, b, splits[i], links)
				_join(d, a, b, splits[i], links)
	_pts = PackedVector2Array()
	_edges = []
	var seen := {}
	for i in segs.size():
		var a2: Vector2 = segs[i][0]
		var b2: Vector2 = segs[i][1]
		var ts: Array = splits[i]
		ts.sort()
		var prev := -1
		for t: float in ts:
			var id := _node(a2.lerp(b2, t))
			if prev >= 0 and prev != id:
				_edge(prev, id, seen)
			prev = id
	for l: Array in links:
		var ia := _node(l[0])
		var ib := _node(l[1])
		if ia != ib:
			_edge(ia, ib, seen)
	_astar = AStar2D.new()
	for i in _pts.size():
		_astar.add_point(i, _pts[i])
	for e: Array in _edges:
		_astar.connect_points(e[0], e[1])


static func _join(e: Vector2, c: Vector2, d: Vector2, split: Array, links: Array) -> void:
	var p := Geometry2D.get_closest_point_to_segment(e, c, d)
	if e.distance_to(p) < JOIN:
		split.append(clampf((p - c).dot(d - c) / (d - c).length_squared(), 0.0, 1.0))
		links.append([e, p])


static func _node(p: Vector2) -> int:
	for i in _pts.size():
		if _pts[i].distance_squared_to(p) < MERGE * MERGE:
			return i
	_pts.append(p)
	return _pts.size() - 1


static func _edge(a: int, b: int, seen: Dictionary) -> void:
	var key := mini(a, b) * 100000 + maxi(a, b)
	if seen.has(key):
		return
	seen[key] = true
	_edges.append([a, b])


static func node_count() -> int:
	ensure()
	return _pts.size()


static func edges() -> Array:
	ensure()
	return _edges


static func node_pos(id: int) -> Vector2:
	return _pts[id]


## The nearest point on any road: [position, node id at one end, node id at the other end].
static func snap(p: Vector2) -> Array:
	ensure()
	var best := INF
	var out: Array = [p, -1, -1]
	for e: Array in _edges:
		var q := Geometry2D.get_closest_point_to_segment(p, _pts[e[0]], _pts[e[1]])
		var d := p.distance_squared_to(q)
		if d < best:
			best = d
			out = [q, e[0], e[1]]
	return out


## Shortest way from one spot to another: straight to the nearest road, along the roads, and the last
## metres straight to the goal. Always starts at `from` and ends at `to`.
static func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	ensure()
	var s := snap(from)
	var d := snap(to)
	var direct := PackedVector2Array([from, to])
	if int(s[1]) < 0 or int(d[1]) < 0:
		return direct
	var sp: Vector2 = s[0]
	var dp: Vector2 = d[0]
	# next door: walking straight is shorter than going to the road and back
	if from.distance_to(to) < from.distance_to(sp) + to.distance_to(dp) + 2.0:
		return direct
	_astar.add_point(_TS, sp)
	_astar.add_point(_TD, dp)
	_astar.connect_points(_TS, s[1])
	_astar.connect_points(_TS, s[2])
	_astar.connect_points(_TD, d[1])
	_astar.connect_points(_TD, d[2])
	if (s[1] == d[1] and s[2] == d[2]) or (s[1] == d[2] and s[2] == d[1]):
		_astar.connect_points(_TS, _TD)
	var path := _astar.get_point_path(_TS, _TD)
	_astar.remove_point(_TS)
	_astar.remove_point(_TD)
	if path.size() < 2:
		return direct
	var out := PackedVector2Array([from])
	for p in path:
		if out[out.size() - 1].distance_squared_to(p) > 0.04:
			out.append(p)
	if out[out.size() - 1].distance_squared_to(to) > 0.04:
		out.append(to)
	return out


static func length(path: PackedVector2Array) -> float:
	var l := 0.0
	for i in path.size() - 1:
		l += path[i].distance_to(path[i + 1])
	return l


## The part of the route that is still ahead of `p` (starts at the nearest point on the line).
static func ahead(path: PackedVector2Array, p: Vector2) -> PackedVector2Array:
	if path.size() < 2:
		return path
	var best := INF
	var bi := 0
	var bq := path[0]
	for i in path.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, path[i], path[i + 1])
		var d := p.distance_squared_to(q)
		if d < best - 0.01:
			best = d
			bi = i
			bq = q
	var out := PackedVector2Array([bq])
	for i in range(bi + 1, path.size()):
		out.append(path[i])
	return out


## How far `p` is from the route line.
static func off_route(path: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	for i in path.size() - 1:
		best = minf(best, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, path[i], path[i + 1])))
	return sqrt(best)


## True when every road node can be reached from the node nearest to `from`.
static func unreachable_from(from: Vector2) -> int:
	ensure()
	var start := int(snap(from)[1])
	if start < 0:
		return _pts.size()
	var adj := {}
	for e: Array in _edges:
		if not adj.has(e[0]):
			adj[e[0]] = []
		if not adj.has(e[1]):
			adj[e[1]] = []
		(adj[e[0]] as Array).append(e[1])
		(adj[e[1]] as Array).append(e[0])
	var seen := {start: true}
	var stack: Array = [start]
	while not stack.is_empty():
		var n: int = stack.pop_back()
		for m: int in adj.get(n, []):
			if not seen.has(m):
				seen[m] = true
				stack.append(m)
	return _pts.size() - seen.size()
