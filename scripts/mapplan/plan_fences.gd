extends RefCounted
## Map package D: fences, hedges and low walls on the lot lines of the new map (docs/full/MAP_PLAN.md 2.6, 2.7).
## A fence only ever runs along a line of its own lot, a little inside it. Every post takes the height of the
## ground under it and every rail or panel runs from post to post, so a fence follows a slope and can neither
## float nor cross a road (lots never touch a road's corridor). Where the driveway and the door path leave the
## lot, the fence has a gap. A line two lots share is fenced once (by the lot whose id sorts first).
## Helper of plan_lots.gd (loaded by path, no class name): its loop calls house / big / farm / ruin / park.

const Cell := preload("res://scripts/mapplan/plan_lot_cell.gd")
const Site := preload("res://scripts/mapplan/plan_lot_site.gd")

const BOARD := 1      # shoulder-high board fence (back yards)
const HEDGE := 2      # hedge under snow
const RAIL := 3       # two rails on posts (ranch style)
const PICKET := 4     # low white picket fence (front yards)
const LIT_HEDGE := 5  # low hedge with a string of lights
const CANDY := 6      # candy-striped posts with a red rope
const LOW_WALL := 7   # knee-high stone wall
const BROKEN := 8     # a rail fence with missing rails and leaning posts (the ruins)
const WOODS := ["#9a7350", "#8a6a4c", "#b08a62", "#f1ece0", "#7d8a7a"]
const INSET := 0.14
const HEDGE_GREENS := ["#3f6b3a", "#456f3c", "#3a6236", "#4b7341", "#3d6a40"]
const BOARD_WOODS := ["#9a7350", "#8a6a4c", "#b08a62", "#a07a55", "#7f5f43", "#b9926a"]


## The same call as plan_lots.gd build(root): one loop fills every lot.
static func build(root: Node3D) -> void:
	(load("res://scripts/mapplan/plan_lots.gd") as GDScript).call("build", root)


## True when this lot fences the line that lies `out` (own x / z, a point just outside the lot).
static func _owns(s: Site, out: Vector2, kinds: Array) -> bool:
	var w := s.w2(out.x, out.y)
	var nb := MapPlan.lot_at(w.x, w.y)
	if nb.is_empty() or not kinds.has(String(nb["kind"])):
		return true
	return s.id < String(nb["id"])


## The fence a back-yard line gets from what lies beyond it (`out`, own x / z): another lot -> `between`,
## a street -> a snowy hedge, open land -> a low wood rail.
static func _back_kind(s: Site, out: Vector2, between: int) -> int:
	if _on_street(s, out):
		return HEDGE
	var w := s.w2(out.x, out.y)
	if MapPlan.lot_at(w.x, w.y).is_empty():
		return RAIL
	return between


## True when the lot point p (own x / z) lies inside a road's corridor (or within a post's width of it).
static func _in_corridor(s: Site, p: Vector2) -> bool:
	var w := s.w2(p.x, p.y)
	return MapPlan.road_dist(w.x, w.y) < 0.25


## A stretch of hedge from p0 to p1 (world points on the ground): rounded, leafy-faceted bushes that overlap,
## each a darker foot, a body and a snowy top, their heights uneven. `scale` 1 = shoulder high, 0.72 = low front
## hedge (which carries the lot's string of lights when `cols` is given).
static func _hedge(cell: Cell, s: Site, p0: Vector3, p1: Vector3, i: int, scale: float, cols: Array, inward: Vector3) -> void:
	var d := p1 - p0
	var l := Vector2(d.x, d.z).length()
	if l < 0.05:
		return
	var yaw := atan2(d.x, d.z)
	var cnt := maxi(1, int(roundf(l / 0.8)))
	var st := cell.surf(Cell.SNOWY)
	# the bushes stand a little inside the line: the ground there is asked at both ends of this stretch
	var q0 := p0 + inward * 0.45
	var q1 := p1 + inward * 0.45
	q0.y = Site.ground(q0.x, q0.z)
	q1.y = Site.ground(q1.x, q1.z)
	for j in cnt:
		var t := (float(j) + 0.5) / float(cnt)
		var k := s.n * 7 + i * 5 + j * 3
		var hgt := (1.0 + 0.16 * float(k % 3) - 0.08 * float((k / 3) % 2)) * scale
		var wid := (0.42 + 0.05 * float((k / 2) % 3)) * (0.85 + 0.15 * scale)
		var leaf := Color(String(HEDGE_GREENS[k % HEDGE_GREENS.size()]))
		var c := q0.lerp(q1, t) + inward * (wid * 0.9 - 0.45)
		# stretched along the run so neighbouring bushes overlap; each turned a little so their facets differ
		var at := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(1.0, 1.0, 1.5)) * Basis(Vector3.UP, 0.45 * float(k % 3)), c + Vector3(0, -0.08, 0))
		FrontGeo.prism(st, Transform3D.IDENTITY, at, wid * 0.85, wid, 0.32 * hgt, 7, leaf.darkened(0.3))
		FrontGeo.prism(st, Transform3D.IDENTITY, at * Transform3D(Basis.IDENTITY, Vector3(0, 0.3 * hgt, 0)), wid, wid * 0.82, 0.42 * hgt, 7, leaf)
		FrontGeo.prism(st, Transform3D.IDENTITY, at * Transform3D(Basis.IDENTITY, Vector3(0, 0.7 * hgt, 0)), wid * 0.84, wid * 0.4, 0.26 * hgt, 7, leaf.lightened(0.08), Color("#f4f7fb"))
		if not cols.is_empty():
			cell.bulb(c + Vector3(0, 0.95 * hgt, 0) + s.xf.basis.z * (wid * 0.6), String(cols[(i + j) % cols.size()]), 0.85)


## True when the point `out` (own x / z, just outside a lot line) lies in or right beside a road's corridor.
static func _on_street(s: Site, out: Vector2) -> bool:
	var w := s.w2(out.x, out.y)
	return MapPlan.road_dist(w.x, w.y) < 2.5


## One straight run of fence from a to b (the lot's own x / z), following the ground. cols: the lot's light colours.
static func run(cell: Cell, s: Site, a: Vector2, b: Vector2, kind: int, cols: Array = [], solid: bool = true) -> void:
	var length := a.distance_to(b)
	if length < 0.9 or kind <= 0:
		return
	# never into a road's corridor: a run whose end reaches into one (corner lots on a curve) is shortened there
	var t_a := 0.0
	var t_b := 1.0
	var dt := 0.4 / length
	while t_a < 1.0 and _in_corridor(s, a.lerp(b, t_a)):
		t_a += dt
	while t_b > t_a and _in_corridor(s, a.lerp(b, t_b)):
		t_b -= dt
	if t_a > 0.0 or t_b < 1.0:
		var na := a.lerp(b, t_a)
		var nb := a.lerp(b, t_b)
		a = na
		b = nb
		length = a.distance_to(b)
		if length < 0.9:
			return
	var step: float = [0.0, 2.2, 1.7, 2.4, 0.52, 1.6, 1.5, 2.0, 2.4][kind]
	var cnt := maxi(1, int(roundf(length / step)))
	var wood := Color(String(WOODS[(s.n / 2) % WOODS.size()]))
	var d2 := s.w2(b.x, b.y) - s.w2(a.x, a.y)
	var along := Basis(Vector3.UP, atan2(d2.x, d2.y))
	# hedges grow on the lot's side of the line (their bushes are wide): the way into the lot, in the world
	var run_mid := (a + b) * 0.5
	var into2 := Vector2(s.cx, (s.front_z + s.back_z) * 0.5) - run_mid
	var run2 := (b - a).normalized()
	into2 = (into2 - run2 * into2.dot(run2)).normalized()
	var inward := s.xf.basis * Vector3(into2.x, 0.0, into2.y)
	var prev := Vector3.ZERO
	var rail_from := Vector3.ZERO
	# pickets stand 0.52 m apart: the ground is asked at every fourth one (where the rails join) and the three
	# between take the straight line (their feet reach 10 cm into the ground, far more than that line can miss)
	var exact := PackedVector3Array()
	if kind == PICKET:
		var i4 := 0
		while i4 <= cnt:
			var q4 := a.lerp(b, float(i4) / float(cnt))
			exact.append(s.g(q4.x, q4.y))
			i4 = mini(i4 + 4, cnt) if i4 < cnt else cnt + 1
	for i in cnt + 1:
		var q := a.lerp(b, float(i) / float(cnt))
		var wp: Vector3
		if kind == PICKET:
			var k0 := i / 4
			if i == cnt:
				wp = exact[exact.size() - 1]
			elif i % 4 == 0:
				wp = exact[k0]
			else:
				var i_a := k0 * 4
				var i_b := mini(i_a + 4, cnt)
				wp = exact[k0].lerp(exact[k0 + 1], float(i - i_a) / float(i_b - i_a))
		else:
			wp = s.g(q.x, q.y)
		match kind:
			BOARD:
				# a wooden privacy fence: warm boards between square posts with caps, a cap rail on top
				var bw := Color(String(BOARD_WOODS[(s.n / 2) % BOARD_WOODS.size()]))
				cell.box(Cell.SNOWY, Vector3(0.15, 1.72, 0.15), Transform3D(along, wp + Vector3(0, 0.7, 0)), bw.darkened(0.25))
				cell.box(Cell.SNOWY, Vector3(0.21, 0.06, 0.21), Transform3D(along, wp + Vector3(0, 1.58, 0)), bw.darkened(0.35))
				if i > 0:
					cell.slab(Cell.SNOWY, prev + Vector3(0, 0.78, 0), wp + Vector3(0, 0.78, 0), 1.25, 0.05, bw.darkened(0.06 * float(i % 2)))
					cell.slab(Cell.SNOWY, prev + Vector3(0, 0.75, 0), wp + Vector3(0, 0.75, 0), 0.06, 0.09, bw.darkened(0.2))
					cell.slab(Cell.SNOWY, prev + Vector3(0, 1.44, 0), wp + Vector3(0, 1.44, 0), 0.07, 0.12, bw.darkened(0.15))
			HEDGE:
				if i > 0:
					_hedge(cell, s, prev, wp, i, 1.0, [], inward)
			RAIL:
				cell.box(Cell.SNOWY, Vector3(0.14, 1.35, 0.14), Transform3D(along, wp + Vector3(0, 0.52, 0)), wood.darkened(0.2))
				if i > 0:
					for ry: float in [0.5, 0.95]:
						cell.slab(Cell.SNOWY, prev + Vector3(0, ry, 0), wp + Vector3(0, ry, 0), 0.12, 0.05, wood)
			PICKET:
				cell.box(Cell.SNOWY, Vector3(0.1, 1.0, 0.035), Transform3D(along, wp + Vector3(0, 0.4, 0)), Color("#f6f3ea"))
				# the two rails run over four pickets at a time (each end on its picket's ground)
				if i == 0:
					rail_from = wp
				elif i % 4 == 0 or i == cnt:
					cell.slab(Cell.SNOWY, rail_from + Vector3(0, 0.3, 0), wp + Vector3(0, 0.3, 0), 0.06, 0.05, Color("#ece7da"))
					cell.slab(Cell.SNOWY, rail_from + Vector3(0, 0.68, 0), wp + Vector3(0, 0.68, 0), 0.06, 0.05, Color("#ece7da"))
					rail_from = wp
			LIT_HEDGE:
				if i > 0:
					_hedge(cell, s, prev, wp, i, 0.72, cols, inward)
			CANDY:
				for j in 4:
					cell.box(Cell.SNOWY, Vector3(0.13, 0.25, 0.13), Transform3D(along, wp + Vector3(0, 0.1 + 0.23 * float(j), 0)), Color("#c8362d") if j % 2 == 0 else Color("#f6f3ea"))
				cell.bulb(wp + Vector3(0, 1.0, 0), "#ffd9a0", 1.2)
				if i > 0:
					var mid := (prev + wp) * 0.5 + Vector3(0, 0.58, 0)
					cell.beam(Cell.SNOWY, prev + Vector3(0, 0.8, 0), mid, 0.05, Color("#c8362d"))
					cell.beam(Cell.SNOWY, mid, wp + Vector3(0, 0.8, 0), 0.05, Color("#c8362d"))
			LOW_WALL:
				if i > 0:
					cell.slab(Cell.SNOWY, prev + Vector3(0, 0.2, 0), wp + Vector3(0, 0.2, 0), 0.7, 0.34, Color("#9da3ab").darkened(0.06 * float(i % 2)))
					cell.slab(Cell.SNOWY, prev + Vector3(0, 0.58, 0), wp + Vector3(0, 0.58, 0), 0.08, 0.44, Color("#b4b9c0"))
			BROKEN:
				var lean := 0.22 * float((s.n + i * 5) % 3 - 1)
				cell.box(Cell.SNOWY, Vector3(0.14, 1.35, 0.14), Transform3D(along * Basis(Vector3(0, 0, 1), lean), wp + Vector3(0, 0.5, 0)), Color("#6b5a4c"))
				if i > 0 and (s.n + i) % 3 != 0:
					cell.slab(Cell.SNOWY, prev + Vector3(0, 0.5, 0), wp + Vector3(0, 0.5 if (s.n + i) % 4 != 1 else 0.12, 0), 0.12, 0.05, Color("#7a6858"))
				if i > 0 and (s.n + i) % 2 == 0:
					cell.slab(Cell.SNOWY, prev + Vector3(0, 0.95, 0), wp + Vector3(0, 0.95, 0), 0.12, 0.05, Color("#7a6858"))
		prev = wp
	if solid and kind != BROKEN:
		# one thin wall a car or a player cannot pass, from end to end along the ground
		var wa := s.g(a.x, a.y)
		var wb := s.g(b.x, b.y)
		var dv := wb - wa
		var l := dv.length()
		if l > 0.5:
			var zz := dv / l
			var xx := Vector3.UP.cross(zz).normalized()
			var hh: float = [0.0, 1.5, 1.2, 1.1, 0.9, 0.9, 0.9, 0.7, 1.0][kind]
			Props.collider_box(Vector3(0.3, hh, l), Transform3D(Basis(xx, zz.cross(xx), zz), (wa + wb) * 0.5 + Vector3(0, hh * 0.5 - 0.1, 0)), cell.node)


# ============================================================================================ house lots
static func house(cell: Cell, s: Site) -> void:
	var p := HouseDecor.plan(s.n)
	var cols: Array = HouseDecor.LIGHT_COLS[int(p.light)]
	var front_kind: int = [0, PICKET, LIT_HEDGE, CANDY][int(p.fence)]
	# behind the house fronts: between two back yards a wooden privacy fence (a hedge on some); along a street a
	# snowy hedge; towards open land a low wood rail. Never a tall fence along a street.
	var between: int = HEDGE if (s.n / 2 + s.n) % 5 == 1 else BOARD
	var x0 := s.cx - s.hw + INSET
	var x1 := s.cx + s.hw - INSET
	var fz := s.front_z - INSET
	var bz := s.back_z + INSET
	var split := float(s.h.get("wall_z", 3.0)) - 1.0     # back-yard fences end a little behind the house front
	var kinds := ["house"]
	for sx: float in [-1.0, 1.0]:
		var ex := x0 if sx < 0.0 else x1
		if not _owns(s, Vector2(s.cx + sx * (s.hw + 0.8), 0.0), kinds):
			continue
		var bk := _back_kind(s, Vector2(s.cx + sx * (s.hw + 1.5), (s.back_z + split) * 0.5), between)
		run(cell, s, Vector2(ex, bz), Vector2(ex, split), bk)
		run(cell, s, Vector2(ex, split), Vector2(ex, fz), front_kind, cols)
	if _owns(s, Vector2(s.cx, s.back_z - 0.8), kinds):
		run(cell, s, Vector2(x0, bz), Vector2(x1, bz), _back_kind(s, Vector2(s.cx, s.back_z - 1.5), between))
	if front_kind != 0:
		# along the sidewalk, open where the driveway and the door path leave the lot
		# a gate in front of every door: the walk from the door to the sidewalk is always free
		var gaps: Array = _drive_gap(s)
		var dx := (s.h.get("door", Vector3.ZERO) as Vector3).x
		gaps.append([dx - 0.95, dx + 0.95])
		_front(cell, s, x0, x1, fz, gaps, front_kind, cols)
		# a pair of gate posts at every opening of a picket front (driveway and door gate)
		if front_kind == PICKET:
			var posts: Array = []
			for gp: Array in gaps:
				posts.append_array(gp)
			for gx: float in posts:
				if gx > x0 + 0.3 and gx < x1 - 0.3 and not _in_corridor(s, Vector2(gx, fz)):
					cell.box(Cell.SNOWY, Vector3(0.18, 1.25, 0.18), Transform3D(s.basis(), s.g(gx, fz, 0.5)), Color("#f6f3ea"))
					cell.box(Cell.SNOWY, Vector3(0.26, 0.08, 0.26), Transform3D(s.basis(), s.g(gx, fz, 1.15)), Color("#dcd6c8"))


## The gap a front fence leaves for the plan's driveway: [[x from, x to]] in the lot's own x ([] without one).
static func _drive_gap(s: Site) -> Array:
	if not s.has_drive:
		return []
	var dx := s.drive_x_at(s.front_z)
	return [[dx - s.drive_w * 0.5 - 0.4, dx + s.drive_w * 0.5 + 0.4]]


## A fence along the lot's front line from x0 to x1, left open at the gaps.
static func _front(cell: Cell, s: Site, x0: float, x1: float, fz: float, gaps: Array, kind: int, cols: Array = []) -> void:
	gaps.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var x := x0
	for gp: Array in gaps:
		if float(gp[0]) - x > 1.2:
			run(cell, s, Vector2(x, fz), Vector2(float(gp[0]), fz), kind, cols)
		x = maxf(x, float(gp[1]))
	if x1 - x > 1.2:
		run(cell, s, Vector2(x, fz), Vector2(x1, fz), kind, cols)


# ============================================================================================ other kinds
## Farm lots: a rail fence round the whole lot, open at the drive.
static func farm(cell: Cell, s: Site) -> void:
	var x0 := s.cx - s.hw + 0.3
	var x1 := s.cx + s.hw - 0.3
	var fz := s.front_z - 0.3
	var bz := s.back_z + 0.3
	run(cell, s, Vector2(x0, bz), Vector2(x0, fz), RAIL)
	run(cell, s, Vector2(x1, bz), Vector2(x1, fz), RAIL)
	run(cell, s, Vector2(x0, bz), Vector2(x1, bz), RAIL)
	var fg: Array = _drive_gap(s)
	var fdx := (s.h.get("door", Vector3.ZERO) as Vector3).x
	fg.append([fdx - 0.95, fdx + 0.95])
	_front(cell, s, x0, x1, fz, fg, RAIL)


## Workshop lots: a board fence down both sides and along the back; the forecourt stays open to the street.
static func big(cell: Cell, s: Site) -> void:
	var x0 := s.cx - s.hw + 0.3
	var x1 := s.cx + s.hw - 0.3
	var bz := s.back_z + 0.3
	var kinds := ["big"]
	var kind := BOARD if s.n % 2 == 0 else LOW_WALL
	for sx: float in [-1.0, 1.0]:
		if _owns(s, Vector2(s.cx + sx * (s.hw + 0.8), 0.0), kinds):
			run(cell, s, Vector2(x0 if sx < 0.0 else x1, bz), Vector2(x0 if sx < 0.0 else x1, s.front_z - 6.5), kind)
	if _owns(s, Vector2(s.cx, s.back_z - 0.8), kinds):
		run(cell, s, Vector2(x0, bz), Vector2(x1, bz), kind)


## Ruin lots: what is left of the fences.
static func ruin(cell: Cell, s: Site) -> void:
	var x0 := s.cx - s.hw + 0.3
	var x1 := s.cx + s.hw - 0.3
	var fz := s.front_z - 0.3
	var bz := s.back_z + 0.3
	if s.n % 3 != 0:
		run(cell, s, Vector2(x0, bz + 2.0), Vector2(x0, fz - 3.0), BROKEN, [], false)
	if s.n % 3 != 1:
		run(cell, s, Vector2(x0 + 2.0, fz), Vector2(-2.5, fz), BROKEN, [], false)
	if s.n % 2 == 0:
		run(cell, s, Vector2(3.0, fz), Vector2(x1 - 1.0, fz), BROKEN, [], false)


## Pocket parks: a low hedge on the two sides and the back.
static func park(cell: Cell, s: Site) -> void:
	var x0 := s.cx - s.hw + 0.5
	var x1 := s.cx + s.hw - 0.5
	var fz := s.front_z - 0.6
	var bz := s.back_z + 0.5
	var kind := LIT_HEDGE if s.n % 2 == 0 else LOW_WALL
	var cols: Array = HouseDecor.LIGHT_COLS[s.n % 5]
	run(cell, s, Vector2(x0, bz), Vector2(x0, fz), kind, cols)
	run(cell, s, Vector2(x1, bz), Vector2(x1, fz), kind, cols)
	run(cell, s, Vector2(x0, bz), Vector2(x1, bz), kind, cols)
