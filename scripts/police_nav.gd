extends RefCounted
## How the Sheriff's cars find their way off the roads: the town as a grid of 3 m cells, each one
## "a car fits here" or not (a physics box test, done only for cells a search actually looks at,
## cached for a while), and A* through the free cells. The path is then straightened wherever a
## straight line stays on free cells, so the cars drive smooth lines instead of grid zigzags.
## Used as: const PoliceNav := preload("res://scripts/police_nav.gd")

const CELL := 3.0
const MAX_EXPAND := 3500
const CACHE_MS := 90000
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

static var _occ: Dictionary = {}     # Vector2i -> [blocked, msec]
static var _shape: BoxShape3D
static var probes := 0               # stats for the AI test


static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


static func cell_center(c: Vector2i) -> Vector3:
	var x := (float(c.x) + 0.5) * CELL
	var z := (float(c.y) + 0.5) * CELL
	return Vector3(x, MapBuilder.height(x, z), z)


## Is there anything solid (walls, trees, fences, props) in this cell between knee and roof height?
static func blocked_cell(space: PhysicsDirectSpaceState3D, c: Vector2i) -> bool:
	var now := Time.get_ticks_msec()
	var e: Variant = _occ.get(c)
	if e != null and now - int(e[1]) < CACHE_MS:
		return bool(e[0])
	var b := _probe(space, cell_center(c))
	_occ[c] = [b, now]
	return b


static func _probe(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	if absf(p.x) > MapBuilder.HALF - 6.0 or absf(p.z) > MapBuilder.HALF - 6.0:
		return true
	if _shape == null:
		_shape = BoxShape3D.new()
		# the whole cell: no gaps between neighbours for a lamp post or a fence end to hide in
		_shape.size = Vector3(CELL, 1.1, CELL)
	probes += 1
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape
	q.transform = Transform3D(Basis(), p + Vector3(0, 1.05, 0))
	q.collision_mask = 1
	return not space.intersect_shape(q, 1).is_empty()


static func clear_cache() -> void:
	_occ.clear()


## Would a car standing at this point be inside something solid? (same test as a grid cell, not cached)
static func blocked_at(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	return _probe(space, Vector3(p.x, MapBuilder.height(p.x, p.z), p.z))


## Is anything solid in the way of a car driving the straight line from a to b? One box test as
## wide as a police car, lying along the line (it follows the slope of the road).
static func blocked_line(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, width: float = 2.4) -> bool:
	var d := b - a
	var flat := Vector2(d.x, d.z).length()
	if flat < 0.05:
		return false
	probes += 1
	var box := BoxShape3D.new()
	box.size = Vector3(width, 1.0, d.length())
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP), (a + b) * 0.5 + Vector3(0, 1.15, 0))
	q.collision_mask = 1
	return not space.intersect_shape(q, 1).is_empty()


## A drivable path from `from` to `to` (world points, smoothed), or empty if the grid can't get
## within `near` cells of the goal.
static func plan(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, near: int = 3) -> PackedVector3Array:
	var blocked := func(c: Vector2i) -> bool: return blocked_cell(space, c)
	var start := cell_of(from)
	var goal := cell_of(to)
	var cells := astar(start, goal, blocked)
	var out := PackedVector3Array()
	if cells.is_empty():
		return out
	var last: Vector2i = cells[cells.size() - 1]
	if maxi(absi(last.x - goal.x), absi(last.y - goal.y)) > near:
		return out
	for c in smooth(cells, blocked):
		out.append(cell_center(c))
	return out


static func _h(a: Vector2i, b: Vector2i) -> float:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	return float(maxi(dx, dy)) + 0.4142 * float(mini(dx, dy))


## A* over grid cells. Returns start..goal, or start..(the reachable cell closest to the goal) if
## the goal can't be reached within max_expand steps. The start and goal cells may be "blocked"
## (a car squeezed against a wall, a player standing next to one). No corner cutting.
static func astar(start: Vector2i, goal: Vector2i, is_blocked: Callable, max_expand: int = MAX_EXPAND) -> Array[Vector2i]:
	var g: Dictionary = {start: 0.0}
	var came: Dictionary = {}
	var closed: Dictionary = {}
	var heap: Array = []
	_push(heap, _h(start, goal), start)
	var best := start
	var best_h := _h(start, goal)
	var n := 0
	while not heap.is_empty() and n < max_expand:
		var cur: Vector2i = _pop(heap)
		if closed.has(cur):
			continue
		closed[cur] = true
		n += 1
		var hc := _h(cur, goal)
		if hc < best_h:
			best_h = hc
			best = cur
		if cur == goal:
			break
		for d in DIRS:
			var nb: Vector2i = cur + d
			if closed.has(nb):
				continue
			if nb != goal and is_blocked.call(nb):
				continue
			if d.x != 0 and d.y != 0 and (is_blocked.call(cur + Vector2i(d.x, 0)) or is_blocked.call(cur + Vector2i(0, d.y))):
				continue
			var ng := float(g[cur]) + (1.4142 if d.x != 0 and d.y != 0 else 1.0)
			if ng < float(g.get(nb, INF)):
				g[nb] = ng
				came[nb] = cur
				_push(heap, ng + _h(nb, goal), nb)
	var out: Array[Vector2i] = []
	var c := best
	while c != start:
		out.push_front(c)
		c = came[c]
	out.push_front(start)
	return out


## Drop every cell a straight line can skip (the line must stay on free cells).
static func smooth(cells: Array[Vector2i], is_blocked: Callable) -> Array[Vector2i]:
	if cells.size() <= 2:
		return cells
	var out: Array[Vector2i] = [cells[0]]
	var i := 0
	while i < cells.size() - 1:
		var j := cells.size() - 1
		while j > i + 1 and not line_free(cells[i], cells[j], is_blocked):
			j -= 1
		out.append(cells[j])
		i = j
	return out


## Every cell under the line from a to b (sampled every third of a cell) is free.
static func line_free(a: Vector2i, b: Vector2i, is_blocked: Callable) -> bool:
	var pa := Vector2(a) + Vector2(0.5, 0.5)
	var pb := Vector2(b) + Vector2(0.5, 0.5)
	var steps := int(ceil(pa.distance_to(pb) * 3.0))
	for k in range(1, steps):
		var p := pa.lerp(pb, float(k) / float(steps))
		var c := Vector2i(floori(p.x), floori(p.y))
		if c != a and c != b and is_blocked.call(c):
			return false
	return true


# ---------------------------------------------------------------- tiny binary heap of [f, cell]
static func _push(heap: Array, f: float, c: Vector2i) -> void:
	heap.append([f, c])
	var i := heap.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if float(heap[p][0]) <= f:
			break
		heap[i] = heap[p]
		i = p
	heap[i] = [f, c]


static func _pop(heap: Array) -> Vector2i:
	var top: Vector2i = heap[0][1]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return top
	var i := 0
	var n := heap.size()
	while true:
		var l := i * 2 + 1
		if l >= n:
			break
		var r := l + 1
		var m := r if r < n and float(heap[r][0]) < float(heap[l][0]) else l
		if float(heap[m][0]) >= float(last[0]):
			break
		heap[i] = heap[m]
		i = m
	heap[i] = last
	return top
