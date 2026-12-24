class_name MapPlan
extends RefCounted
## The one truth about the new map "Evergreen Valley": everything here is read from data/map_plan.json, which is
## written only by tools/map_plan_gen.py (docs/full/MAP_PLAN.md). Builders never type a coordinate: they ask here.
## Units: metres, x east, z south, y up. Angles in radians. Same answers on every PC (plain data, no randomness).
##
## How to use it (the short list every builder needs):
##   ground      height(x, z)  surface_height(x, z)  base_height(x, z)  water_at(x, z)  free_ground(x, z, r)
##   roads       edges()  nodes()  edge_points(id)  road_class(cls)  nearest_road(x, z)  road_dist(x, z)  route(a, b)
##   lots        lots(district_id, kind)  lot(id)  lot_at(x, z)  lot_xform(id)  door(id)
##   places      places()  place(id)  anchor(id)  door(id)  buying_door(id)  buying_bay(id)  spot(id)
##   areas       district_at(x, z)  wild_at(x, z)  is_wild(x, z)  ranch()  ranch_zone(id)  feature(id)
##   traffic     lane_edges()  signals()  roundabouts()  circles()  parking_bays()  crossings()
## Facing rule: a lot's or place's transform has its +Z axis pointing AT ITS STREET (models face +Z in this
## project, so a model placed with that transform shows its front door to the street).

const PATH := "res://data/map_plan.json"
## The switch for the whole game. While false, today's map is the world and the new map is only built when the
## game is started with `-- --newmap` (or BHR_NEWMAP=1). The lead flips it once when ground, roads, lots and
## traffic stand.
const DEFAULT_ON := true   # --- map seat --- the new map is the game (switch-over, docs/full/MAP_PLAN.md section 6); `-- --oldmap` keeps today's map for one release
const CELL := 40.0          # lookup grid for road pieces and lots
const REACH := 56.0         # widest corridor + shoulder: a road piece is listed in every cell this near
const PAD_LIFT := 0.12      # a building's floor stands this far above the street at its door
const PAD_FLAT := 1.5       # level ground this far round a building box, then it blends into the land
const STEP_WALL := 0.5      # a pad this far above or below its street meets it by steps or a low wall (lot "front_step")
const PAD_ROAD := 2.0       # the ground this far outside a road corridor stays at the road's height (pads blend in beyond)
const BANK := 0.8           # river banks and the lake shore stand this far above the ice
const BED := 1.4            # the bed lies this far under the ice
const ROAD_BLEND := 6.0     # road pieces whose corridor edge is this near the nearest one's share the road height
const ROAD_EXTRA := 3.0     # a piece carries its own grade on this far past its ends (one straight road: exact)
const ROAD_ROUND := 1.0     # distances to a centre line are rounded this much (no crease along a centre line)
const WATER_REACH := 64.0   # water_dist() is exact up to this far from a river; further away it only says "far"

static var _d: Dictionary = {}
static var _loaded := false
static var _on := -1
static var _edges: Array = []
static var _nodes: Dictionary = {}       # id -> node row
static var _lots: Array = []
static var _lot_by_id: Dictionary = {}
static var _place_by_id: Dictionary = {}
static var _district_poly: Array = []     # [id, PackedVector2Array]
static var _wild_poly: Array = []         # [id, PackedVector2Array, predators: bool]
static var _hills: Array = []
static var _ox := 0.0                     # the plan's origin (town frame -> plan frame), see tools/map_plan_gen.py
static var _oz := 0.0
static var _datum := 0.0                  # taken off the raw land so that the ranch home is at height 0
static var _home := PackedFloat32Array()  # x0, z0, x1, z1, blend of the ranch home (level, height 0)
static var _rx: Dictionary = {}          # place id -> rehouse_xf() (asked by place code every frame)
static var _flats: Array = []             # rows [x0, z0, x1, z1, y, blend]
static var _bounds := Rect2()
static var _rim := 110.0
static var _rim_push: Array = []        # rows [side 0 W 1 E 2 N 3 S, room, lo, hi]: a pad + ramp within the rim (rim_dist)
# road pieces as flat lists (fast lookups): one row per straight piece of an edge, plus one per turning circle
static var _sx0 := PackedFloat32Array()
static var _sz0 := PackedFloat32Array()
static var _sx1 := PackedFloat32Array()
static var _sz1 := PackedFloat32Array()
static var _sy0 := PackedFloat32Array()
static var _sy1 := PackedFloat32Array()
static var _shw := PackedFloat32Array()   # half width of the carriageway (turning circle: its radius)
static var _scor := PackedFloat32Array()  # half width of the corridor (carriageway + sidewalk or green buffer)
static var _ss := PackedFloat32Array()    # metres along its edge where the piece starts
static var _sedge := PackedInt32Array()   # edge id (-1: turning circle)
static var _grid: Dictionary = {}         # Vector2i -> Array of piece rows (int)
static var _lot_grid: Dictionary = {}     # Vector2i -> Array of lot rows (int)
static var _adj: Dictionary = {}          # node id -> Array of [other node id, edge id, seconds]
static var _compat: Array = []
# river pieces as flat lists + grid (like the road pieces); the lake is one formula
static var _wx0 := PackedFloat32Array()
static var _wz0 := PackedFloat32Array()
static var _wx1 := PackedFloat32Array()
static var _wz1 := PackedFloat32Array()
static var _wy0 := PackedFloat32Array()
static var _wy1 := PackedFloat32Array()
static var _whalf := PackedFloat32Array()
static var _wgrid: Dictionary = {}        # Vector2i -> Array of river piece rows within WATER_REACH
static var _lake := PackedFloat32Array()  # cx, cz, rx, rz, ice y (empty: no lake)
static var _w_y := 0.0                    # answer of _water(): ice height of the nearest water
# building boxes of the lots as flat lists (row = lot row): centre, facing, half sizes, floor height, level?
static var _bx := PackedFloat32Array()
static var _bz := PackedFloat32Array()
static var _bfx := PackedFloat32Array()
static var _bfz := PackedFloat32Array()
static var _bhw := PackedFloat32Array()
static var _bhd := PackedFloat32Array()
static var _by := PackedFloat32Array()
static var _blevel := PackedByteArray()
static var _q_i := -1                     # answer of _near(): piece row, distance to its centre line, 0..1 along it
static var _q_d := 0.0
static var _q_t := 0.0
static var _q_best := 0.0                 # _near(): distance from the point to the nearest corridor's edge


# ============================================================================================ the switch, the data
## Will: say whether the new map is the world in this run. Any PC. Callers may assume: the same answer all run.
static func on() -> bool:
	if _on < 0:
		var args := OS.get_cmdline_user_args()
		# `--oldmap` keeps today's map for one release after DEFAULT_ON flips (docs/full/MAP_PLAN.md section 6)
		_on = 1 if ((DEFAULT_ON or args.has("--newmap") or OS.get_environment("BHR_NEWMAP") == "1") and not args.has("--oldmap")) else 0
	return _on == 1


## Tests only: force the switch (true / false).
static func force(v: bool) -> void:
	_on = 1 if v else 0
	_rx.clear()


## Will: give the whole plan as read from the JSON (read only - never change it). Callers may assume: {} if the file is missing.
static func data() -> Dictionary:
	_load()
	return _d


## Will: say whether this run is the small, fast test world on the new map: `-- --newmap --yard`. Only the ranch
## plot, its drive, the livestock market corner and about 300 m of Valley Road are built (yard_rect()).
static func yard() -> bool:
	return on() and Settings.cl_yard


## Will: give the rectangle of the small test world (x, z).
static func yard_rect() -> Rect2:
	var pl := ranch_plot()
	return Rect2(pl.position.x - 110.0, pl.position.y - 110.0, pl.size.x + 110.0 + 260.0, pl.size.y + 220.0)


## Will: give the rectangle of the proof corner on Maple Hill (docs/full/MAP_PLAN.md, section 4).
static func proof_corner() -> Rect2:
	_load()
	var r: Array = _d.get("proof_corner", [0, 0, 0, 0])
	return Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))


## Will: give the plan's origin: add it to a point of the "town frame" (the frame tools/map_plan_gen.py is written
## in: Old Town plaza near 150, 45) to get the game's coordinates. Builders do not need it; tests and tools do.
static func origin() -> Vector2:
	_load()
	return Vector2(_ox, _oz)


## Will: give the region as a rectangle in x, z. Nothing is built in the outer `rim()` metres of it.
static func bounds() -> Rect2:
	_load()
	return _bounds


## Will: give the width of the unbuildable forest-and-mountain rim inside bounds().
static func rim() -> float:
	_load()
	return _rim


# ============================================================================================ ground
## Will: give the distance from a point to the map's edge as the rim (forest and mountain) sees it: the plain
## distance, except where a level pad with its ramp (a flat: the airfield) or a reserved area comes within rim() of
## an edge: there the whole rim is squeezed into the room left between the ramp and that edge, so the rim starts
## beyond the pad's edge + its ramp (nothing of it on the pad), easing back to the plain distance over RIM_SIDE beside
## the pad. base_height(), the ground builder and the rim forest use it.
static func rim_dist(x: float, z: float) -> float:
	_load()
	return _rim_dist(x, z, _bounds, _rim, _rim_push)


const RIM_SIDE := 80.0       # beside a pad that squeezes the rim, the rim eases back to its plain width over this
const RIM_ROOM := 20.0       # the least room the squeezed rim gets


## rim_dist() as a pure function (the ground builder's worker threads call it with their own copies).
static func _rim_dist(x: float, z: float, b: Rect2, rim: float, push: Array) -> float:
	var fw := 1.0
	var fe := 1.0
	var fn := 1.0
	var fs := 1.0
	for p: PackedFloat32Array in push:
		var along := z if p[0] < 1.5 else x
		var lat := maxf(maxf(p[2] - along, along - p[3]), 0.0)
		if lat >= RIM_SIDE:
			continue
		var f := lerpf(1.0, rim / p[1], 1.0 - smoothstep(0.0, RIM_SIDE, lat))
		match int(p[0]):
			0:
				fw = maxf(fw, f)
			1:
				fe = maxf(fe, f)
			2:
				fn = maxf(fn, f)
			_:
				fs = maxf(fs, f)
	return minf(minf((x - b.position.x) * fw, (b.end.x - x) * fe), minf((z - b.position.y) * fn, (b.end.y - z) * fs))


## The rows of _rim_push: every flat grown by its ramp and every reserved area that comes within the rim of an edge.
static func _make_rim_push() -> void:
	_rim_push.clear()
	var boxes: Array[Rect2] = []
	for fl: PackedFloat32Array in _flats:
		boxes.append(Rect2(fl[0], fl[1], fl[2] - fl[0], fl[3] - fl[1]).grow(fl[5]))
	for rs: Array in _d.get("reserved", []):
		boxes.append(Rect2(float(rs[1]), float(rs[2]), float(rs[3]), float(rs[4])))
	for g: Rect2 in boxes:
		var rooms := [g.position.x - _bounds.position.x, _bounds.end.x - g.end.x, g.position.y - _bounds.position.y, _bounds.end.y - g.end.y]
		for side in 4:
			if float(rooms[side]) < _rim:
				var lo := g.position.y if side < 2 else g.position.x
				var hi := g.end.y if side < 2 else g.end.x
				_rim_push.append(PackedFloat32Array([float(side), maxf(float(rooms[side]), RIM_ROOM), lo, hi]))


## Will: give the height of the land before roads, lots and water shape it (gentle waves + named hills + rim;
## level at height 0 on the ranch home, which is today's ranch clearing).
static func base_height(x: float, z: float) -> float:
	_load()
	var tx := x - _ox
	var tz := z - _oz
	var h := 6.0 - _datum + 2.2 * sin(tx * 0.0061 + 1.3) * cos(tz * 0.0053 - 0.4) + 1.4 * sin(tx * 0.013 - tz * 0.011)
	for hl: PackedFloat32Array in _hills:
		var dx := x - hl[0]
		var dz := z - hl[1]
		var s := hl[2] * 0.5
		h += hl[3] * exp(-(dx * dx + dz * dz) / (2.0 * s * s))
	var rim_d := _rim_dist(x, z, _bounds, _rim, _rim_push)   # the rim starts beyond every pad + ramp near the edge
	if rim_d < _rim:
		# --- mapb seat --- the rim is a natural edge, not a square: where it starts to rise wanders 0..70 m towards
		# the edge, its height 34..62 m, with knolls on it; nothing changes more than _rim from the edge (no road or
		# lot is there). plan_ground.gd Eval.base() is the same arithmetic.
		var wob := 35.0 + 22.0 * sin(x * 0.0113 + 1.7) * cos(z * 0.0097 - 0.6) + 13.0 * sin(x * 0.029 - z * 0.023 + 0.4)
		var rd := rim_d + wob * smoothstep(_rim, _rim - 25.0, rim_d)
		var t := 1.0 - clampf(rd / _rim, 0.0, 1.0)
		var amp := 48.0 * (0.72 + 0.28 * sin(x * 0.0061 - z * 0.0047 + 2.1) + 0.12 * sin(x * 0.017 + z * 0.013))
		h += amp * t * t * (3.0 - 2.0 * t)
		h += 9.0 * sin(x * 0.021 + 0.3) * sin(z * 0.019 - 1.1) * (1.0 - smoothstep(55.0, _rim - 5.0, rim_d)) * t
		# --- mapb seat end ---
	if _home.size() == 5:
		# the ranch home (today's ranch clearing) is level at height 0: every number of RanchSpots stays true
		var hx := maxf(maxf(_home[0] - x, x - _home[2]), 0.0)
		var hz := maxf(maxf(_home[1] - z, z - _home[3]), 0.0)
		if hx < _home[4] and hz < _home[4]:
			h *= smoothstep(0.0, _home[4], sqrt(hx * hx + hz * hz))
	return h


## Will: give the height of the GROUND at a point: the land, levelled to the road inside a road corridor and
## blended back over the shoulder, level round every building box, cut down to the bed inside rivers and the lake
## (also under bridges). The ground mesh, everything standing on the ground and every scatter use this.
static func height(x: float, z: float) -> float:
	_load()
	var h := base_height(x, z)
	var wd := _water(x, z)
	var wy := _w_y
	if wd < 40.0:
		# the valley floor: banks are level across the water
		h = lerpf(wy + BANK, h, smoothstep(0.0, 40.0, wd))
	for fl: PackedFloat32Array in _flats:
		var ddx := maxf(maxf(fl[0] - x, x - fl[2]), 0.0)
		var ddz := maxf(maxf(fl[1] - z, z - fl[3]), 0.0)
		if ddx < fl[5] and ddz < fl[5]:
			h = lerpf(fl[4], h, smoothstep(0.0, fl[5], sqrt(ddx * ddx + ddz * ddz)))
	var cor_d := 1000.0
	if _near(x, z):
		cor_d = _q_best
		h = lerpf(_road_y(x, z), h, smoothstep(2.0, 26.0, cor_d))
	if cor_d > 0.0:
		h = _pads(h, x, z, cor_d)
	if wd < 3.0:
		h = lerpf(wy - BED, h, smoothstep(-3.0, 3.0, wd))
	return h


## Will: give the height of what you stand or drive on: the road deck on a carriageway (also on a bridge),
## the ice on water, the ground elsewhere. Spawn points, parked cars and route arrows use this.
static func surface_height(x: float, z: float) -> float:
	_load()
	if _near(x, z) and _q_d <= _shw[_q_i]:
		return _road_y(x, z)
	if _water(x, z) < 0.0:
		return _w_y
	return height(x, z)


## Will: give the height of the road surface the nearest roads make at a point (the carriageway's height on a
## carriageway, the height the land blends to beside it). Smooth everywhere: where the nearest road piece changes
## (junctions, bends) the pieces share it (ROAD_BLEND), so no mesh that follows it can step. The road builder lays
## its surface on this, the ground builder its ground. Callers may assume: the land's height far from any road.
static func road_height(x: float, z: float) -> float:
	_load()
	if not _near(x, z):
		return base_height(x, z)
	return _road_y(x, z)


## The road height at (x, z) right after _near(x, z) answered true: every piece whose corridor edge lies within
## ROAD_BLEND of the nearest one's shares, weighted (nearest + ROAD_BLEND - its own)^2 (distances rounded by
## ROAD_ROUND so the weights have no corner on a centre line); each gives its centre line's
## height at the point's projection, carried on along its own grade up to ROAD_EXTRA past its ends.
## (tools/map_height.py is the same arithmetic in Python, for the plan checks map_steps.py and map_pads.py.)
static func _road_y(x: float, z: float) -> float:
	var rows: Array = _grid[Vector2i(floori(x / CELL), floori(z / CELL))]
	# pass 1: the nearest corridor edge by the rounded distance sqrt(d^2 + ROAD_ROUND^2) (smooth on a centre line)
	var best := INF
	for r: int in rows:
		var bx := _sx0[r]
		var bz := _sz0[r]
		var ddx := _sx1[r] - bx
		var ddz := _sz1[r] - bz
		var ll := ddx * ddx + ddz * ddz
		var tt := 0.0
		if ll > 0.000001:
			tt = clampf(((x - bx) * ddx + (z - bz) * ddz) / ll, 0.0, 1.0)
		var fx := x - (bx + ddx * tt)
		var fz := z - (bz + ddz * tt)
		best = minf(best, sqrt(fx * fx + fz * fz + ROAD_ROUND * ROAD_ROUND) - _scor[r])
	var lim := best + ROAD_BLEND
	var sw := 0.0
	var sy := 0.0
	for r: int in rows:
		var ax := _sx0[r]
		var az := _sz0[r]
		var dx := _sx1[r] - ax
		var dz := _sz1[r] - az
		var l2 := dx * dx + dz * dz
		var tu := 0.0
		if l2 > 0.000001:
			tu = ((x - ax) * dx + (z - az) * dz) / l2
		var t := clampf(tu, 0.0, 1.0)
		var ex := x - (ax + dx * t)
		var ez := z - (az + dz * t)
		var rel := sqrt(ex * ex + ez * ez + ROAD_ROUND * ROAD_ROUND) - _scor[r]
		if rel >= lim:
			continue
		var w := lim - rel
		w *= w
		if l2 > 0.000001:
			var e := ROAD_EXTRA / sqrt(l2)
			tu = clampf(tu, -e, 1.0 + e)
		sy += w * lerpf(_sy0[r], _sy1[r], tu)
		sw += w
	return sy / sw if sw > 0.0 else lerpf(_sy0[_q_i], _sy1[_q_i], _q_t)


## The level pads round a point (cor_d > 0: outside every road corridor). Among the level lots whose building box
## is within 8 m, the boxes within PAD_FLAT of the nearest box share the pad height, weighted (nearest + PAD_FLAT -
## its own)^2: inside its own box a lot's pad always wins, whatever the order of the lots. The level weight is 0 up to
## PAD_ROAD outside a road corridor and rises to 1 at the box, so a box near the sidewalk is level too.
static func _pads(h: float, x: float, z: float, cor_d: float) -> float:
	var key := Vector2i(floori(x / CELL), floori(z / CELL))
	if not _lot_grid.has(key):
		return h
	var lots_here: Array = _lot_grid[key]
	var bmin := 8.0
	for li: int in lots_here:
		if _blevel[li] != 0:
			bmin = minf(bmin, _bdist(li, x, z))
	if bmin >= 8.0:
		return h
	var lim := bmin + PAD_FLAT
	# the 2 m beside a corridor stay at the road's height (PAD_ROAD); boxes stand at least 3 m out (the plan's
	# BOX_GAP), so the pad blends in over the metre between
	var road_w := smoothstep(PAD_ROAD + 4.0, PAD_ROAD + 8.0, cor_d)   # far from roads: full weight; near: the ramp below
	var e_out := maxf(cor_d - PAD_ROAD, 0.0)
	var sw := 0.0
	var sp := 0.0
	var sc := 0.0
	for li: int in lots_here:
		if _blevel[li] == 0:
			continue
		var bd := _bdist(li, x, z)
		if bd >= lim or bd >= 8.0:
			continue
		var w := lim - bd
		w *= w
		var pw := maxf(road_w, smoothstep(0.0, 1.0, e_out / maxf(e_out + bd, 0.001)))
		sw += w
		sp += w * (_by[li] + PAD_LIFT)
		sc += w * (1.0 - smoothstep(PAD_FLAT, 8.0, bd)) * pw
	if sw <= 0.0:
		return h
	return lerpf(h, sp / sw, sc / sw)


## Distance from a point to a lot's building box (0 inside).
static func _bdist(li: int, x: float, z: float) -> float:
	var dx := x - _bx[li]
	var dz := z - _bz[li]
	var u := maxf(absf(dx * _bfz[li] - dz * _bfx[li]) - _bhw[li], 0.0)
	var v := maxf(absf(dx * _bfx[li] + dz * _bfz[li]) - _bhd[li], 0.0)
	return sqrt(u * u + v * v)


## Will: name what is under a point: "asphalt", "dirt", "gravel" (carriageway by road class), "walk" (sidewalk),
## "ice" (river, lake), "snow" (everything else).
static func surface_at(x: float, z: float) -> String:
	_load()
	if _near(x, z):
		if _q_d <= _shw[_q_i]:
			if _sedge[_q_i] < 0:
				return "asphalt"
			return String(road_class(String((_edges[_sedge[_q_i]] as Dictionary)["cls"])).get("surface", "asphalt"))
		if _q_d <= _scor[_q_i] and _sedge[_q_i] >= 0 and float(road_class(String((_edges[_sedge[_q_i]] as Dictionary)["cls"])).get("walk", 0.0)) > 0.0:
			return "walk"
	if water_dist(x, z) < 0.0:
		return "ice"
	return "snow"


## Will: give the distance to the nearest water's edge in metres: below 0 inside a river or the lake.
## Callers may assume: exact up to about 60 m from water; further away a larger number (at least 60) that only
## means "far".
static func water_dist(x: float, z: float) -> float:
	_load()
	return _water(x, z)


## Will: name the water at a point: "" on land, "lake" on the lake, "river" on a river.
static func water_at(x: float, z: float) -> String:
	_load()
	if _water(x, z) >= 0.0:
		return ""
	if _lake.size() == 5:
		var lx := (x - _lake[0]) / _lake[2]
		var lz := (z - _lake[1]) / _lake[3]
		if lx * lx + lz * lz <= 1.0:
			return "lake"
	return "river"


## Will: give the height of the ice of the nearest water (rivers within about 60 m, else the lake).
static func water_level(x: float, z: float) -> float:
	_load()
	_water(x, z)
	return _w_y


## Will: say whether a disc of radius r is free to take a tree, a rock or any other scatter: inside the region
## and off its rim, off every road corridor, off every lot, off water (1 m), off reserved ground and features.
## This is the ONLY question a scatter may ask; buildings never ask - they get a lot.
static func free_ground(x: float, z: float, r: float = 0.0) -> bool:
	_load()
	if not _bounds.grow(-_rim + r).has_point(Vector2(x, z)):
		return false
	if road_dist(x, z) < r:
		return false
	if water_dist(x, z) < r + 1.0:
		return false
	for rs: Array in _d.get("reserved", []):
		if Rect2(float(rs[1]), float(rs[2]), float(rs[3]), float(rs[4])).grow(r).has_point(Vector2(x, z)):
			return false
	var key := Vector2i(floori(x / CELL), floori(z / CELL))
	if _lot_grid.has(key):
		for li: int in _lot_grid[key]:
			if _lot_dist(_lots[li], x, z) < r:
				return false
	return true


# ============================================================================================ roads
## Will: give the table of one road class: w (carriageway width), walk (sidewalk each side), buffer (green strip),
## speed (traffic, m/s), cruise (player, m/s), grade, lanes, surface. Classes: highway, main, road, street, lane, alley, drive.
static func road_class(cls: String) -> Dictionary:
	_load()
	return (_d.get("classes", {}) as Dictionary).get(cls, {})


## Will: give every junction and road end: {id, x, z, y, type, deg, arms: [edge ids]}. Types: roundabout, signal,
## stop_side_road, t_give_way, all_way_stop, driveway_apron, turning_circle, ends_in_place, bend.
static func nodes() -> Array:
	_load()
	return _d.get("nodes", [])


## Will: give one junction by id ({} if unknown).
static func node(id: int) -> Dictionary:
	_load()
	return _nodes.get(id, {})


## Will: give every road piece between two junctions: {id, name, cls, a, b (node ids), len, max_grade, district,
## pts: [[x, z, y], ...] from a to b}. The index in this list is the edge id.
static func edges() -> Array:
	_load()
	return _edges


## Will: give one road piece by id ({} if unknown).
static func edge(id: int) -> Dictionary:
	_load()
	return _edges[id] if id >= 0 and id < _edges.size() else {}


## Will: give the centre line of a road piece as world points (x, y, z), from its node a to its node b.
static func edge_points(id: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for q: Array in edge(id).get("pts", []):
		out.append(Vector3(float(q[0]), float(q[2]), float(q[1])))
	return out


## Will: give every road piece in the shape the old MapBuilder.side_roads() had: [[Vector2, ...], width, "asphalt"
## or "dirt"], for old code that still loops over it (MapBuilder.side_roads() forwards here). New code uses edges().
static func side_roads_compat() -> Array:
	_load()
	if _compat.is_empty():
		var only := yard_rect() if yard() else Rect2()
		for e: Dictionary in _edges:
			if yard() and not only.has_point(Vector2(float(e["pts"][0][0]), float(e["pts"][0][1]))):
				continue   # the small test world: only its own roads
			var c := road_class(String(e["cls"]))
			var line: Array = []
			for q: Array in e["pts"]:
				line.append(Vector2(float(q[0]), float(q[1])))
			_compat.append([line, float(c.get("w", 8.0)), "asphalt" if String(c.get("surface", "asphalt")) == "asphalt" else "dirt"])
	return _compat


## Will: give the named streets: {name, cls, closed, district, length, ends, note, pts [[x, z], ...] (the whole
## centre line, for street-name labels on the map)}.
static func streets() -> Array:
	_load()
	return _d.get("streets", [])


## Will: give the turning circles: {road, x, z, r, y}.
static func circles() -> Array:
	_load()
	return _d.get("circles", [])


## Will: give the bridges: {edge, road, x, z, s0, s1 (metres along the edge), span, deck_y}.
static func bridges() -> Array:
	_load()
	return _d.get("bridges", [])


## Will: give the distance from a point to the edge of the nearest road CORRIDOR (carriageway + sidewalk or green
## buffer): 0 or less means inside one, where nothing but the road builder's own furniture may stand.
## Callers may assume: 1000.0 when no road is within about 50 m.
static func road_dist(x: float, z: float) -> float:
	_load()
	if not _near(x, z):
		return 1000.0
	return _q_d - _scor[_q_i]


## Will: say whether a point is on a carriageway (margin widens it).
static func on_road(x: float, z: float, margin: float = 0.0) -> bool:
	_load()
	return _near(x, z) and _q_d <= _shw[_q_i] + margin


## Will: describe the nearest road to a point: {edge (id, -1 for a turning circle), name, cls, point (Vector3 on
## the centre line), dist (to the centre line), s (metres along the edge), dir (Vector3, a to b), half (half the
## carriageway width)}. Callers may assume: {} when no road is within about 50 m.
static func nearest_road(x: float, z: float) -> Dictionary:
	_load()
	if not _near(x, z):
		return _nearest_slow(x, z)
	return _piece_info(_q_i, _q_d, _q_t)


## Will: give the fastest way by road between two points as world points on the centre lines (for the route
## line, the arrow, the police). Callers may assume: at least [from, to]; no route found = just those two.
static func route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var info := route_info(from, to)
	return info["points"]


## Will: the same route with its numbers: {points: PackedVector3Array, metres, seconds (at each class's cruise
## speed), streets: [names in order]}.
static func route_info(from: Vector3, to: Vector3) -> Dictionary:
	_load()
	var out := {"points": PackedVector3Array([from, to]), "metres": from.distance_to(to), "seconds": from.distance_to(to) / 15.0, "streets": []}
	var ra := _nearest_slow(from.x, from.z)
	var rb := _nearest_slow(to.x, to.z)
	if ra.is_empty() or rb.is_empty() or int(ra["edge"]) < 0 or int(rb["edge"]) < 0:
		return out
	var ea: Dictionary = _edges[int(ra["edge"])]
	var eb: Dictionary = _edges[int(rb["edge"])]
	var sa := float(ra["s"])
	var sb := float(rb["s"])
	var pts := PackedVector3Array([from])
	var names: Array = []
	if int(ea["id"]) == int(eb["id"]):
		pts.append_array(_edge_slice(ea, sa, sb))
		names.append(String(ea["name"]))
	else:
		# shortest time over the junction graph, starting from both ends of the first road piece
		var ca := float(road_class(String(ea["cls"])).get("cruise", 12.0))
		var best: Dictionary = {int(ea["a"]): sa / ca, int(ea["b"]): (float(ea["len"]) - sa) / ca}
		var prev: Dictionary = {}
		var done: Dictionary = {}
		while true:
			var u := -1
			var ut := INF
			for k: int in best:
				if not done.has(k) and float(best[k]) < ut:
					ut = float(best[k])
					u = k
			if u < 0:
				break
			done[u] = true
			for row: Array in _adj.get(u, []):
				var v := int(row[0])
				var nt := ut + float(row[2])
				if not best.has(v) or nt < float(best[v]):
					best[v] = nt
					prev[v] = [u, int(row[1])]
		var cb := float(road_class(String(eb["cls"])).get("cruise", 12.0))
		var ta := float(best.get(int(eb["a"]), INF)) + sb / cb
		var tb := float(best.get(int(eb["b"]), INF)) + (float(eb["len"]) - sb) / cb
		if is_inf(ta) and is_inf(tb):
			return out
		var last := int(eb["a"]) if ta <= tb else int(eb["b"])
		var chain: Array = []   # [edge id, from node]
		var cur := last
		while prev.has(cur):
			chain.push_front([int(prev[cur][1]), int(prev[cur][0])])
			cur = int(prev[cur][0])
		pts.append_array(_edge_slice(ea, sa, 0.0 if cur == int(ea["a"]) else float(ea["len"])))
		names.append(String(ea["name"]))
		for step: Array in chain:
			var e: Dictionary = _edges[int(step[0])]
			var fwd := int(e["a"]) == int(step[1])
			pts.append_array(_edge_slice(e, 0.0 if fwd else float(e["len"]), float(e["len"]) if fwd else 0.0))
			if names.is_empty() or String(names[-1]) != String(e["name"]):
				names.append(String(e["name"]))
		pts.append_array(_edge_slice(eb, 0.0 if last == int(eb["a"]) else float(eb["len"]), sb))
		if String(names[-1]) != String(eb["name"]):
			names.append(String(eb["name"]))
		out["seconds"] = minf(ta, tb)
	pts.append(to)
	var m := 0.0
	for i in pts.size() - 1:
		m += pts[i].distance_to(pts[i + 1])
	out["points"] = pts
	out["metres"] = m
	if int(ea["id"]) == int(eb["id"]):
		out["seconds"] = m / float(road_class(String(ea["cls"])).get("cruise", 12.0))
	out["streets"] = names
	return out


## Will: give a postal address for a point: "14 Maple Lane" inside a lot, "Maple Lane" beside a road, "" in the wild.
static func address_at(x: float, z: float) -> String:
	var l := lot_at(x, z)
	if not l.is_empty():
		return String(l.get("address", l.get("road", "")))
	var r := nearest_road(x, z)
	return String(r.get("name", "")) if not r.is_empty() and float(r.get("dist", 1000.0)) < 60.0 else ""


# ============================================================================================ lots and places
## Will: give the lots, all or only those of one district id and / or one kind ("house", "shop", "block", "big",
## "rural", "ruin", "pad"). A lot: {id, road, side, number, address, kind, use (its kind, or "place:<id>"), x, z
## (centre), yaw (degrees, +Z to the street), w (frontage), d (depth), corners [[x, z] x 4], front [x, z], door
## [x, z], face [x, z] (unit vector to the street), bld {x, z, w, d} (the building box), curb [x, z] (driveway
## meets the carriageway), y (pad height), district, level (false: keep the land as it is, a park)}.
static func lots(district_id: String = "", kind: String = "") -> Array:
	_load()
	if district_id == "" and kind == "":
		return _lots
	var out: Array = []
	for l: Dictionary in _lots:
		if (district_id == "" or String(l.get("district", "")) == district_id) and (kind == "" or String(l.get("kind", "")) == kind):
			out.append(l)
	return out


## Will: give one lot by id ({} if unknown).
static func lot(id: String) -> Dictionary:
	_load()
	return _lot_by_id.get(id, {})


## Will: give the lot a point lies in ({} if none).
static func lot_at(x: float, z: float) -> Dictionary:
	_load()
	var key := Vector2i(floori(x / CELL), floori(z / CELL))
	if _lot_grid.has(key):
		for li: int in _lot_grid[key]:
			if _lot_dist(_lots[li], x, z) <= 0.0:
				return _lots[li]
	return {}


## Will: give where a lot's building stands: origin = middle of its building box on the pad (floor height),
## +Z towards its street. Takes a lot id or a lot row. Callers may assume: identity for an unknown lot.
static func lot_xform(lot_or_id: Variant) -> Transform3D:
	_load()
	var l: Dictionary = lot_or_id if lot_or_id is Dictionary else lot(String(lot_or_id))
	if l.is_empty():
		return Transform3D.IDENTITY
	var b: Dictionary = l["bld"]
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(l["yaw"]))), Vector3(float(b["x"]), float(l["y"]) + PAD_LIFT, float(b["z"])))


## Will: give the named places: {id, name, kind, lot, address, x, z, district, today (where it stood on the old map), buys (bool)}.
static func places() -> Array:
	_load()
	return _d.get("places", [])


## Will: give one named place by id ({} if unknown), e.g. place("casino").
static func place(id: String) -> Dictionary:
	_load()
	return _place_by_id.get(id, {})


## Will: give where a named place is built: origin = middle of its building box on its pad, +Z towards its
## street. A place's own builder puts ONE parent node at this transform and keeps its inner numbers as offsets.
## Callers may assume: identity for an unknown place (and one warning in the log).
static func anchor(place_id: String) -> Transform3D:
	_load()
	var p := place(place_id)
	if p.is_empty():
		push_warning("MapPlan.anchor: no place '%s' in the plan" % place_id)
		return Transform3D.IDENTITY
	return lot_xform(String(p["lot"]))


## Will: give the front door of a place or a lot (id of either) as a ground point on its street side.
## Callers may assume: Vector3.ZERO for an unknown id.
static func door(id: String) -> Vector3:
	var l := _lot_of(id)
	if l.is_empty():
		return Vector3.ZERO
	var q: Array = l["door"]
	return Vector3(float(q[0]), float(l["y"]) + PAD_LIFT, float(q[1]))


## Will: give the buying door of a shop that buys goods (a marked spot at the kerb side of its lot where you walk
## up or park). Callers may assume: Vector3.ZERO if the place buys nothing or is unknown.
static func buying_door(id: String) -> Vector3:
	var l := _lot_of(id)
	var q: Array = l.get("buy", [])
	if q.size() < 2:
		return Vector3.ZERO
	return Vector3(float(q[0]), height(float(q[0]), float(q[1])), float(q[1]))


## Will: give the parking bay at a shop's buying door: origin on the carriageway edge, -Z along the direction
## of travel. Callers may assume: identity if the place has none.
static func buying_bay(id: String) -> Transform3D:
	var l := _lot_of(id)
	var q: Array = l.get("buy_bay", [])
	if q.size() < 3:
		return Transform3D.IDENTITY
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(q[2]))), Vector3(float(q[0]), surface_height(float(q[0]), float(q[1])), float(q[1])))


## Will: give the big pads (lots of kind "pad": one per big named place).
static func pads() -> Array:
	return lots("", "pad")


## Will: give every named spot of the plan as {id: Vector3 on the ground} (the story's and the chores' spots:
## ranch spots of design 7.1, shop doors, Hollowbrook, the airfield, Starfall House, the hunting-ground signs).
static func spots() -> Dictionary:
	_load()
	var out := {}
	var sp: Dictionary = _d.get("spots", {})
	for id: String in sp:
		var q: Array = sp[id]
		out[id] = Vector3(float(q[0]), surface_height(float(q[0]), float(q[1])), float(q[1]))
	return out


## Will: give one named spot on the ground. Callers may assume: Vector3.ZERO for an unknown id.
static func spot(id: String) -> Vector3:
	_load()
	var sp: Dictionary = _d.get("spots", {})
	if not sp.has(id):
		return Vector3.ZERO
	var q: Array = sp[id]
	return Vector3(float(q[0]), surface_height(float(q[0]), float(q[1])), float(q[1]))


## Will: hand every spot of the plan to Spots (scripts/spots.gd), so Spots.at("cabin_door") answers for the new
## map. Called once by the world builder when on() is true; place seats may still refine a spot with Spots.put().
static func feed_spots() -> void:
	var all := spots()
	var only := yard_rect() if yard() else Rect2()
	for id: String in all:
		var p: Vector3 = all[id]
		if yard() and not only.has_point(Vector2(p.x, p.z)):
			continue   # the small test world: Spots.has() is false for what is not built
		Spots.put(id, p)


# ============================================================================================ re-housing today's places
## Where each re-housed place stood on TODAY's map: id -> [x, z, front yaw, floor y]: the middle of its building
## and the way its front door looks (0 = towards +z / south, PI / 2 = +x / east, PI = -z / north, -PI / 2 = -x /
## west), floor y = the height of its floor today (0 when left out). Pick x, z so that today's front wall lands on
## the plan's door line: middle = today's front minus half the plan's building depth (lot "bld" d). Re-housing a place = one row here, its builder under one node with rehouse_xf(), its
## position checks through to_today() (docs/full/MAP_PLAN.md section 5).
const TODAY_FRAMES := {
	# --- rh2 seat (country places) ---
	"rink": [-246.0, 189.85, 0.0, 0.2],   # the winter village (160 x 63): front = its south edge z 197; its floor (L 0.5) stands 0.3 m over the pad on a snow terrace (the plan's ground round the small pad rises up to 0.2 m), a ramp at the front
	"outfitters": [-279.15, 74.0, PI / 2.0],   # Bonk & Bramble: front (local +Z) looks east, front wall x -272 (SHOP_POS + D / 2)
	"range": [-276.95, 104.0, PI / 2.0],   # Bramble's Range (23.6 x 36 m) turned to fit its 49 x 27.5 m pad: its long east side (x -263.2) to Bear Woods Road, lanes along the road
	"raceway": [-219.25, -281.0, PI / 2.0],   # the paddock: front = its east fence x -205.5 (PADDOCK.end.x + 0.5); the circuit is the plan's own
	"livestock": [118.0, 33.75, PI],   # the shop shell (SHOP_SPOTS z + 5.5 = 21.5) at the front middle of its yard box; yard: rh2_places.gd
	"treefarm": [0.0, 0.0, 0.0],   # rows [0, 0, 0]: no single spot today (MapDense found one): built in the pad's own numbers
	"windmills": [0.0, 0.0, 0.0],   # today five lone windmills round the map edge: now a row on their pad
	"pondpark": [0.0, 0.0, 0.0],   # today round the town pond: now the hut and fire by the lake
	"campground": [205.0, -293.5, 0.0],   # Frostfire Campground: sign side (+z) to the road, front line c.z + 21
	"northpole": [-150.0, -287.75, 0.0],   # North Pole Lodge: porch and sign (+z) to the road, front line c.z + 22
	"lumber": [325.0, 237.25, 0.0],   # Timberline Lumber Mill: its 44 m long yard (x 303..347) along Sawmill Street, front z 251 (truck, new sign)
	"auction": [158.0, -124.5, 0.0],   # horse auction ring + grandstand: bleachers and sign (+z) to the road, front z -108
	"snowberry": [-52.5, 47.0, PI],   # Snowberry Farm: the drive came from the north; door line at the barn's front z 30.5 (hay and sign before it), field shortened
	"dragstrip": [379.5, 247.0, PI / 2.0],   # Snowblast Dragway: start line (377, 215) on the plan strip's east end (450, 563), the run (-z today) going west
	"castle": [356.5, -357.0, -PI / 2.0, 40.0],   # Snowcrown Castle (summit y 40 today): on a 112 x 96 summit pad the forecourt front (x 308.5) is the door line; on a smaller one it stands centred and the forecourt stays off (PoiCastle._forecourt_fits)
	"sledhill": [0.0, 0.0, 0.0],   # Sled Hill: today the hill was MapBuilder's ground bump; now the plan's hill, the hut on the pad (rh2_places.gd)
	# --- end rh2 seat ---
	"cinema": [252.0, 237.6, 0.0],     # front wall z 253 on the plan's door line (CinemaHall.ZF - 15.4)
	"hardware": [228.0, -21.5, 0.0],    # the town's shop shell: SHOP_SPOTS z - 5.5 (MapBuilder._shop_shell)
	"cavebar": [0.0, -403.0, 0.0, 11.0],   # level box 26 m deep: 14 m forecourt, then the mouth (0, -404) and the tunnel; floor on today's pad at 11 m
	# --- rh1 seat --- the town's places (Old Town, New Evergreen). Main Street shells as hardware: SHOP_SPOTS z -/+ 5.5
	"general": [118.0, -21.5, 0.0],
	"diner": [140.0, -21.5, 0.0],
	"post": [162.0, -21.5, 0.0],
	"bank": [184.0, -21.5, 0.0],
	"clothes": [140.0, 21.5, PI],        # north side of today's Main Street: door looks -z
	"market": [313.0, -70.0, -PI * 0.5],   # FreshMart (MapExpansion._shopfront building-e), door looks west
	"casino": [326.0, 275.0, 0.0],      # CasinoHall: front wall z 286 5.5 m behind the door line, its walk (to z 293.6) on the pad
	"arcade": [312.85, 175.0, -PI * 0.5],   # ArcadeHall: front wall x 306 2.5 m behind the door line, its walk on the pad
	"realty": [280.5, -70.0, PI * 0.5],   # East Avenue front (building x 277, door spot x 287) 0.5 m inside the door line
	"clinic": [277.0, -100.0, PI * 0.5],
	"garage": [313.0, 70.0, -PI * 0.5],
	"gas": [40.0, -24.7, 0.0],           # MapBuilder._gas_station: the sign at z -15.9 just inside the door line
	"gas2": [279.0, 72.0, PI * 0.5],     # East Avenue's canopy and pumps (x 277..285) looking at the avenue
	"bank_hq": [151.15, 42.0, PI * 0.5],   # Snowcap Savings (MoneyExt.SPOT 150, 42 looking east): its forecourt (to x 162) on the pad
	"tuning": [264.5, 193.0, PI * 0.5],   # TuningGarage: hall x 244..262 open to the east, forecourt to x 288.6 on the pad
	"toys": [309.5, -100.0, -PI * 0.5],   # Tumbletop Toys (East Avenue x 313, pavement front to x 303) on a Main Street lot
	"coffee": [206.0, 21.5, PI],         # The Mitten Cup: the Main Street front at (206, 21.5) looking north
	"hotel": [0.0, 0.0, 0.0],            # Marshmallow Motel: a filler found by search today, built round its own origin
	"cityhall": [274.0, 112.5, PI * 0.5],   # the Sheriff's Office (x 277, z 104) and the City Hall beside it, looking east
	"chapel": [-95.0, -31.45, 0.0],      # MapDressing._chapel: door z -20.95 just inside the door line
	"watertower": [101.0, -79.0, 0.0],
	"xmasmarket": [176.0, 46.25, PI],    # the market stalls round (176, 50), their board (190, 38) at the street; the square goes to the plaza
	"radio": [1.0, 1.0, 0.0],            # MapDense landmarks: today found by a search, built round their own origin
	"funfair": [0.0, 7.5, 0.0],
	"snowmanpark": [0.0, 6.5, 0.0],
	"toyworks": [0.0, 9.5, 0.0],
	"library": [0.0, 0.0, 0.0],          # today only a board on a Main Street front: a building of its own round its origin
	"station": [250.0, -112.65, 0.0],    # MapExpansion._train_station: the house's back (z -106.5) on the street, rails behind
	"windmillgreen": [-120.9, 345.0, PI * 0.5],   # HomesExt park (x -148..-107.5, its board at the east edge on the street)
	# --- end rh1 seat ---
}


## Will: say whether a place stands on its pad of the new map (new map on, the place in the plan and in
## TODAY_FRAMES). False on today's map: then every caller keeps today's numbers.
static func rehoused(place_id: String) -> bool:
	return on() and TODAY_FRAMES.has(place_id) and not place(place_id).is_empty()


## Will: give the transform that carries a place's TODAY coordinates (x, z as on today's map, y = 0 at its floor)
## onto its pad: today's front looks at the pad's street. Identity when the place is not re-housed.
static func rehouse_xf(place_id: String) -> Transform3D:
	var known: Variant = _rx.get(place_id)
	if known != null:
		return known
	if not rehoused(place_id):
		_rx[place_id] = Transform3D.IDENTITY
		return Transform3D.IDENTITY
	var f: Array = TODAY_FRAMES[place_id]
	var today := Transform3D(Basis(Vector3.UP, float(f[2])), Vector3(float(f[0]), float(f[3]) if f.size() > 3 else 0.0, float(f[1])))
	_rx[place_id] = anchor(place_id) * today.affine_inverse()
	return _rx[place_id]


## Will: carry a point written in a place's today coordinates (y from its floor) into the world.
## Not re-housed: the point comes back unchanged.
static func from_today(place_id: String, p: Vector3) -> Vector3:
	return rehouse_xf(place_id) * p


## Will: carry a world point into a place's today coordinates, so a position check written with today's numbers
## keeps working on the pad (y then counts from the pad's floor). Not re-housed: unchanged.
static func to_today(place_id: String, p: Vector3) -> Vector3:
	return rehouse_xf(place_id).affine_inverse() * p


## Will: turn a direction written in today's coordinates (a door's facing, a car's heading) into the world's.
static func dir_from_today(place_id: String, d: Vector3) -> Vector3:
	return rehouse_xf(place_id).basis * d


static var _ring := PackedVector2Array()
static var _ring_cum := PackedFloat32Array()


## Will: give a point of the ring highway (Evergreen Ring, the closed road round the town) at angle-like t: the same
## parameter MapBuilder.loop_point() takes on today's map (0..TAU once round). The sprint course and other loop users
## ask this on the new map. Callers may assume: Vector2.ZERO if the plan has no ring.
static func ring_point(t: float) -> Vector2:
	_load()
	if _ring.is_empty():
		for st: Dictionary in streets():
			if bool(st.get("closed", false)) and String(st["cls"]) == "highway":
				for q: Array in st["pts"]:
					_ring.append(Vector2(float(q[0]), float(q[1])))
				break
		if _ring.size() < 3:
			return Vector2.ZERO
		if _ring[0].distance_to(_ring[_ring.size() - 1]) > 0.1:
			_ring.append(_ring[0])
		_ring_cum.resize(_ring.size())
		_ring_cum[0] = 0.0
		for i in range(1, _ring.size()):
			_ring_cum[i] = _ring_cum[i - 1] + _ring[i].distance_to(_ring[i - 1])
	var total := _ring_cum[_ring_cum.size() - 1]
	var s := fposmod(t, TAU) / TAU * total
	var i := _ring_cum.bsearch(s)
	i = clampi(i, 1, _ring.size() - 1)
	var seg := maxf(_ring_cum[i] - _ring_cum[i - 1], 0.001)
	return _ring[i - 1].lerp(_ring[i], clampf((s - _ring_cum[i - 1]) / seg, 0.0, 1.0))


## Will: give where the townsfolk stroll on the new map: rows [Rect2 (x, z, w, d), count, seed] - both sidewalks of
## Main Street through Old Town and through downtown, Old Town Plaza, the lake park. (world.gd spawns them.)
static func crowds() -> Array:
	_load()
	var out: Array = []
	var c := road_class("main")
	var hw := float(c.get("w", 12.0)) * 0.5
	var walk := float(c.get("walk", 3.0))
	var seed := 100
	for dist_id: String in ["oldtown", "downtown"]:
		var x0 := INF
		var x1 := -INF
		var z := 0.0
		for st: Dictionary in streets():
			if String(st["name"]) != "Main Street":
				continue
			for q: Array in st["pts"]:
				if district_at(float(q[0]), float(q[1])) == dist_id:
					x0 = minf(x0, float(q[0]))
					x1 = maxf(x1, float(q[0]))
					z = float(q[1])
		if x1 - x0 < 40.0:
			continue
		for side: float in [-1.0, 1.0]:
			var zz := z + side * (hw + walk * 0.5) - (walk - 0.6) * 0.5
			out.append([Rect2(x0 + 10.0, zz, x1 - x0 - 20.0, walk - 0.6), 4, seed])
			seed += 100
	for f: Dictionary in features():
		if String(f.get("id", "")) == "plaza" and f.get("rect") is Array:
			var r: Array = f["rect"]
			out.append([Rect2(float(r[0]) + 8.0, float(r[1]) + 8.0, float(r[2]) - 16.0, float(r[3]) - 16.0), 6, seed])
			seed += 100
	var pk := lot(String(place("pondpark").get("lot", "")))
	if not pk.is_empty():
		out.append([Rect2(float(pk["x"]) - 12.0, float(pk["z"]) - 8.0, 24.0, 16.0), 4, seed])
	return out


## Will: give rows for the map screen in the shape Ext.places() uses: [name, Vector2(x, z), kind].
static func label_places() -> Array:
	var out: Array = []
	for p: Dictionary in places():
		out.append([String(p["name"]), Vector2(float(p["x"]), float(p["z"])), String(p["kind"])])
	return out


# ============================================================================================ districts, wild areas, ranch, features
## Will: give the districts: {id, name, kind, poly [[x, z], ...], budget {draws, tris}, why}.
static func districts() -> Array:
	_load()
	return _d.get("districts", [])


## Will: give one district by id ({} if unknown).
static func district(id: String) -> Dictionary:
	for ds: Dictionary in districts():
		if String(ds["id"]) == id:
			return ds
	return {}


## Will: give the id of the district a point lies in ("" outside all of them).
static func district_at(x: float, z: float) -> String:
	_load()
	var p := Vector2(x, z)
	for row: Array in _district_poly:
		if Geometry2D.is_point_in_polygon(p, row[1]):
			return String(row[0])
	return ""


## Will: give the wild areas: {id, name, animals: [...], predators (bool), poly, signs: [[x, z], ...]}.
static func wild_areas() -> Array:
	_load()
	return _d.get("wild", [])


## Will: give the id of the wild area a point lies in ("" outside): "bear_woods", "wolf_ridge", "hollowbrook",
## "whitetail_meadows". HuntExt.zone_at() answers with this.
static func wild_at(x: float, z: float) -> String:
	_load()
	var p := Vector2(x, z)
	for row: Array in _wild_poly:
		if Geometry2D.is_point_in_polygon(p, row[1]):
			return String(row[0])
	return ""


## Will: say whether predators may be at a point (inside a wild area that has predators). Whitetail Meadows is a
## hunting ground without predators: false there. Public roads stay safe (design 13.1): false on and within 10 m
## of the ring, a main road, a country road or a street; lanes and private drives inside a wild area (Bear Woods
## Road, Hollowbrook's streets, the hidden lane through Wolf Ridge) are part of it.
static func is_wild(x: float, z: float) -> bool:
	_load()
	var p := Vector2(x, z)
	for row: Array in _wild_poly:
		if bool(row[2]) and Geometry2D.is_point_in_polygon(p, row[1]):
			if _near(x, z) and _q_d - _scor[_q_i] < 10.0 and _sedge[_q_i] >= 0:
				var cls := String((_edges[_sedge[_q_i]] as Dictionary)["cls"])
				if cls != "lane" and cls != "drive" and cls != "alley":
					return false
			return true
	return false


## Will: give the ranch block: {plot [x, z, w, d], gate [x, z], gate_road, yard [x, z], start {...}, zones [...], wild_ring}.
static func ranch() -> Dictionary:
	_load()
	return _d.get("ranch", {})


## Will: give the ranch land as a rectangle in x, z.
static func ranch_plot() -> Rect2:
	var pl: Array = ranch().get("plot", [0, 0, 0, 0])
	return Rect2(float(pl[0]), float(pl[1]), float(pl[2]), float(pl[3]))


## Will: say whether a point is on the ranch land (margin shrinks it).
static func on_ranch(x: float, z: float, margin: float = 0.0) -> bool:
	return ranch_plot().grow(-margin).has_point(Vector2(x, z))


## Will: give one named zone of the ranch as a rectangle (design 7.1: "yard", "barn_meadow", "creek_pasture",
## "hill_top", "far_meadow", "woodlot", "fields", "pond"). Callers may assume: an empty Rect2 for an unknown id.
static func ranch_zone(id: String) -> Rect2:
	for zn: Dictionary in ranch().get("zones", []):
		if String(zn["id"]) == id:
			var r: Array = zn["rect"]
			return Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
	return Rect2()


## Will: give where a rectangular feature lies: origin = its middle on what you stand on there (the ice for the ice
## rink on the lake), +Z along its short side, X along its long side when yaw is 0 (rotated by the feature's yaw,
## degrees). E.g. MapPlan.feature_xf("rink_ice") for the Big Freeze ice rink (165 x 65 m, `feature("rink_ice")`).
## Callers may assume: identity for an unknown feature or one without a rect.
static func feature_xf(id: String) -> Transform3D:
	var f := feature(id)
	if f.is_empty() or not (f.get("rect") is Array):
		return Transform3D.IDENTITY
	var r: Array = f["rect"]
	var c := Vector2(float(r[0]) + float(r[2]) * 0.5, float(r[1]) + float(r[3]) * 0.5)
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(f.get("yaw", 0.0)))), Vector3(c.x, surface_height(c.x, c.y), c.y))


## Will: give the ground features that are not streets: {id, name, kind ("runway", "taxiway", "apron", "strip",
## "track", "square", "fence", "gate", "sign"), w, pts [[x, z], ...] or rect [x, z, w, d], closed}.
static func features() -> Array:
	_load()
	return _d.get("features", [])


## Will: give one ground feature by id ({} if unknown), e.g. feature("runway").
static func feature(id: String) -> Dictionary:
	for f: Dictionary in features():
		if String(f["id"]) == id:
			return f
	return {}


## Will: give the level grounds (runway, drag strip, plaza, ranch yard, Far Meadow ...): {id, rect [x, z, w, d], y,
## blend}. height() already flattens them; this is for the builders that draw them.
static func flats() -> Array:
	_load()
	return _d.get("flats", [])


## Will: give the reserved rectangles no lot or scatter may take: [[name, x, z, w, d], ...].
static func reserved() -> Array:
	_load()
	return _d.get("reserved", [])


# ============================================================================================ traffic, parking, walking
## Will: give the road pieces that carry town traffic (every class but alley and drive), ready for the lane graph:
## {id, name, cls, a, b, pts: PackedVector2Array (x, z), ys: PackedFloat32Array, speed (m/s), prio (3 highway,
## 2 main and road, 1 street, 0 lane), width}.
static func lane_edges() -> Array:
	_load()
	var out: Array = []
	for e: Dictionary in _edges:
		var cls := String(e["cls"])
		if cls == "alley" or cls == "drive":
			continue
		var c := road_class(cls)
		var pts := PackedVector2Array()
		var ys := PackedFloat32Array()
		for q: Array in e["pts"]:
			pts.append(Vector2(float(q[0]), float(q[1])))
			ys.append(float(q[2]))
		out.append({"id": int(e["id"]), "name": String(e["name"]), "cls": cls, "a": int(e["a"]), "b": int(e["b"]), "pts": pts, "ys": ys,
			"speed": float(c.get("speed", 10.0)), "prio": int({"highway": 3, "main": 2, "road": 2, "street": 1}.get(cls, 0)), "width": float(c.get("w", 8.0))})
	return out


## Will: give the junctions with traffic lights (node rows of type "signal").
static func signals() -> Array:
	return _nodes_of("signal")


## Will: give the roundabouts (node rows of type "roundabout"; kerb radius in data()["roundabout_r"], 15 m).
static func roundabouts() -> Array:
	return _nodes_of("roundabout")


## Will: give the parking bays, all or of one district: {x, z, yaw (degrees, along the kerb), road, district,
## kind ("kerb" on a street, "lot" in a car park or forecourt), lot (id, for kind "lot")}. Parked scenery cars
## stand only in these. Callers may assume: [] until the plan holds them.
static func parking_bays(district_id: String = "") -> Array:
	_load()
	var all: Array = _d.get("parking", [])
	if district_id == "":
		return all
	var out: Array = []
	for b: Dictionary in all:
		if String(b.get("district", "")) == district_id:
			out.append(b)
	return out


## Will: give the zebra crossings: {node, edge, x, z, yaw (degrees, across the road), len (road width), w (3 m)}.
## Callers may assume: [] until the plan holds them.
static func crossings() -> Array:
	_load()
	return _d.get("crossings", [])


# ============================================================================================ nodes of the built world
## Will: give (and make on first use) the one parent node of a part, e.g. MapPlan.part_root(root, "PlanRoads").
static func part_root(root: Node3D, part_name: String) -> Node3D:
	var n := root.get_node_or_null(part_name) as Node3D
	if n == null:
		n = Node3D.new()
		n.name = part_name
		root.add_child(n)
	return n


## Will: give (and make on first use) the node of one district under a part, e.g. the houses of "maple":
## MapPlan.district_root(MapPlan.part_root(root, "PlanLots"), "maple"). Districts are what sleeps when far.
static func district_root(part: Node3D, district_id: String) -> Node3D:
	var nm := "D_" + (district_id if district_id != "" else "country")
	var n := part.get_node_or_null(nm) as Node3D
	if n == null:
		n = Node3D.new()
		n.name = nm
		part.add_child(n)
	return n


# ============================================================================================ checks
## Rule checks (empty = pass): the plan is there, has no findings, and this file reads it the way the plan means it.
static func selftest() -> Array:
	var bad: Array = []
	_load()
	if _d.is_empty():
		return ["mapplan: data/map_plan.json is missing or not readable"]
	var findings: Array = _d.get("findings", [])
	if not findings.is_empty():
		bad.append("mapplan: the plan has %d findings (run python tools/map_plan_gen.py)" % findings.size())
	if _edges.size() < 100 or _lots.size() < 400 or places().size() < 40:
		bad.append("mapplan: too little in the plan (%d edges, %d lots, %d places)" % [_edges.size(), _lots.size(), places().size()])
	for e: Dictionary in _edges:
		if not _nodes.has(int(e["a"])) or not _nodes.has(int(e["b"])):
			bad.append("mapplan: edge %d has an unknown node" % int(e["id"]))
			break
	for n: Dictionary in nodes():
		if int(n["deg"]) == 1 and not ["turning_circle", "ends_in_place"].has(String(n["type"])):
			bad.append("mapplan: dead end at %.0f, %.0f" % [float(n["x"]), float(n["z"])])
	for p: Dictionary in places():
		if lot(String(p["lot"])).is_empty():
			bad.append("mapplan: place '%s' has no lot" % String(p["id"]))
	# every lot keeps off every corridor, and its door looks at a road
	var on_corridor := 0
	var blind := 0
	for l: Dictionary in _lots:
		for c: Array in l["corners"]:
			if road_dist(float(c[0]), float(c[1])) < -0.1:
				if not (bool(l.get("head", false))):
					on_corridor += 1
				break
		var f: Array = l["front"]
		if road_dist(float(f[0]), float(f[1])) > 12.0:
			blind += 1
	if on_corridor > 0:
		bad.append("mapplan: %d lots reach into a road corridor" % on_corridor)
	if blind > 0:
		bad.append("mapplan: %d lots have no street at their front" % blind)
	# heights: a road point is at its road height, a building box is level
	var e0: Dictionary = _edges[0]
	var q: Array = (e0["pts"] as Array)[1]
	if absf(height(float(q[0]), float(q[1])) - float(q[2])) > 0.6 and water_dist(float(q[0]), float(q[1])) > 3.0:
		bad.append("mapplan: the ground on a road centre is not at the road's height")
	var tilted := 0
	for l: Dictionary in lots("", "house"):
		var b: Dictionary = l["bld"]
		var bx := float(b["x"])
		var bz := float(b["z"])
		var h0 := height(bx, bz)
		var fx := float(l["face"][0])
		var fz := float(l["face"][1])
		for s: float in [-0.45, 0.45]:
			if absf(height(bx - fz * s * float(b["w"]), bz + fx * s * float(b["w"])) - h0) > 0.05:
				tilted += 1
				break
	if tilted > 0:
		bad.append("mapplan: %d house boxes do not stand on level ground" % tilted)
	if anchor("casino") == Transform3D.IDENTITY:
		bad.append("mapplan: anchor('casino') is not set")
	var rp := ranch_plot()
	if rp.size.x < 320.0 or rp.size.y < 280.0:
		bad.append("mapplan: the ranch plot is smaller than the design asks (320 x 280 m)")
	var g: Array = ranch().get("gate", [0, 0])
	var ox := _ox
	var oz := _oz
	if is_wild(float(g[0]), float(g[1])) or is_wild(ox + 150.0, oz):
		bad.append("mapplan: predators at the ranch gate or in Old Town")
	var rt := route_info(Vector3(float(g[0]), 0.0, float(g[1])), Vector3(ox + 150.0, 0.0, oz))
	if (rt["points"] as PackedVector3Array).size() < 6 or float(rt["metres"]) < 600.0 or float(rt["metres"]) > 2200.0:
		bad.append("mapplan: no sensible route from the ranch gate to Old Town (%.0f m)" % float(rt["metres"]))
	if free_ground(ox + 150.0, oz, 1.0):
		bad.append("mapplan: free_ground says the middle of Main Street is free")
	# the design's spots, buying doors, areas
	var sp := spots()
	for id: String in Spots.IDS:
		if not sp.has(id):
			bad.append("mapplan: the design's spot '%s' is not in the plan" % id)
	var gate3 := Vector3(float(g[0]), 0.0, float(g[1]))
	var unreachable := 0
	for p: Dictionary in places():
		var pid := String(p["id"])
		if bool(p.get("buys", false)):
			var bay := buying_bay(pid)
			if buying_door(pid) == Vector3.ZERO or bay == Transform3D.IDENTITY or not on_road(bay.origin.x, bay.origin.z, 0.5):
				bad.append("mapplan: shop '%s' buys goods but has no buying door, or its bay is not on the carriageway" % pid)
		var way := route_info(gate3, door(pid))
		if (way["points"] as PackedVector3Array).size() < 4 or is_inf(float(way["seconds"])):
			unreachable += 1
	if unreachable > 0:
		bad.append("mapplan: %d places cannot be reached by road from the ranch gate" % unreachable)
	if wild_at(ox + 400.0, oz - 800.0) != "bear_woods" or wild_at(ox - 1000.0, oz - 200.0) != "whitetail_meadows" or is_wild(ox - 1000.0, oz - 200.0) or not is_wild(ox + 400.0, oz - 800.0):
		bad.append("mapplan: wild areas answer wrongly (Bear Woods has predators, Whitetail Meadows has none)")
	if district_at(ox + 150.0, oz - 50.0) != "oldtown" or district_at(ox + 600.0, oz + 50.0) != "downtown" or district_at(float(g[0]) - 60.0, float(g[1])) != "ranch":
		bad.append("mapplan: district_at() does not know Old Town, downtown or the ranch")
	if signals().size() < 10 or roundabouts().size() < 5 or lane_edges().size() < 100 or parking_bays().size() < 500 or crossings().size() < 50:
		bad.append("mapplan: traffic rows are thin (%d lights, %d roundabouts, %d lane pieces, %d bays, %d zebras)" % [
			signals().size(), roundabouts().size(), lane_edges().size(), parking_bays().size(), crossings().size()])
	for br: Dictionary in bridges():
		var bx2 := float(br["x"])
		var bz2 := float(br["z"])
		if surface_height(bx2, bz2) - height(bx2, bz2) < 1.0 or water_dist(bx2, bz2) > 0.0:
			bad.append("mapplan: the bridge of %s has no water under its deck" % String(br["road"]))
	for fl: Dictionary in flats():
		var fr: Array = fl["rect"]
		var cx := float(fr[0]) + float(fr[2]) * 0.5
		var cz := float(fr[1]) + float(fr[3]) * 0.5
		if road_dist(cx, cz) > 30.0 and lot_at(cx, cz).is_empty() and absf(height(cx, cz) - float(fl["y"])) > 0.05:
			bad.append("mapplan: level ground '%s' is not at its height" % String(fl["id"]))
	# no steps in the ground: the proof corner of Maple Hill (docs/full/MAP_PLAN.md, 4) sampled every 6 m. The metre
	# between the road-level band beside a corridor and a building box is where a pad meets its street: a pad more
	# than STEP_WALL off its street rises there steeply on purpose, and the lots builder draws steps or a low wall
	# (lot "front_step"); those are counted apart, not as steps.
	var steps := 0
	var walls := 0
	var worst := 0.0
	var pc := proof_corner()
	var gx := pc.position.x
	while gx <= pc.end.x:
		var gz := pc.position.y
		while gz <= pc.end.y:
			var h1 := height(gx, gz)
			var jump := maxf(absf(height(gx + 0.5, gz) - h1), absf(height(gx, gz + 0.5) - h1))
			if jump > 0.45:
				var rd := road_dist(gx, gz)
				var lt := lot_at(gx, gz)
				if rd > PAD_ROAD - 0.6 and rd < PAD_ROAD + 1.8 and not lt.is_empty() and bool(lt.get("level", true)) 						and absf(float(lt["y"]) + PAD_LIFT - road_height(gx, gz)) > STEP_WALL:
					walls += 1
				else:
					steps += 1
					worst = maxf(worst, jump)
			gz += 6.0
		gx += 6.0
	if steps > 0:
		bad.append("mapplan: the ground has %d steps in the proof corner (worst %.2f m in half a metre)" % [steps, worst])
	print("[mapplan] proof corner: %d steps, %d places where a pad meets its street by a wall or steps" % [steps, walls])
	# what one height() costs (the ground builder calls it once per vertex): town, country and river bank mixed
	var t_us := Time.get_ticks_usec()
	var calls := 0
	var tx := ox - 900.0
	while tx <= ox + 900.0:
		var tz := oz - 600.0
		while tz <= oz + 600.0:
			height(tx, tz)
			calls += 1
			tz += 13.0
		tx += 13.0
	print("[mapplan] height(): %.1f microseconds per call over %d calls; steepest half-metre step in the proof corner %.2f m" % [
		float(Time.get_ticks_usec() - t_us) / float(maxi(calls, 1)), calls, worst])
	# the old entry points answer from the plan while the new map is on
	var was := _on
	force(true)
	if absf(MapBuilder.height(ox + 123.0, oz - 45.0) - height(ox + 123.0, oz - 45.0)) > 0.001 or MapBuilder.side_roads().is_empty() or MapBuilder.flat_dist(ox + 150.0, oz) != 0.0:
		bad.append("mapplan: MapBuilder.height / side_roads / flat_dist do not forward to the plan")
	_on = was
	# the ranch stands where today's ranch stands: gate at (-168, 0), the home clearing level at height 0
	if absf(float(g[0]) + 168.0) > 0.01 or absf(float(g[1])) > 0.01:
		bad.append("mapplan: the ranch gate is not at (-168, 0), so RanchSpots would be wrong on the new map")
	for q2: Vector2 in [Vector2(-218, 0), Vector2(-246, -32), Vector2(-250, 30), Vector2(-186, 24), Vector2(-212, -38), Vector2(-268, -58), Vector2(-170, 56)]:
		if absf(height(q2.x, q2.y)) > 0.12:
			bad.append("mapplan: the ranch home is not level at height 0 at %s (%.2f)" % [str(q2), height(q2.x, q2.y)])
	return bad


# ============================================================================================ inside
## Rule checks of the ground's smoothness (empty = pass), for the unit tests; the full scans are the Python plan
## checks tools/map_steps.py and tools/map_pads.py (same arithmetic). Roads: round every junction (where the nearest
## road piece changes) the carriageway height never steps - the second difference over 25 cm stays under 2 cm.
## Pads: under every level lot's building box the ground is the lot's floor (y + PAD_LIFT) within 1 cm.
static func height_check() -> Array:
	_load()
	var bad: Array = []
	var steps := 0
	var worst := 0.0
	var where := Vector2.ZERO
	for n: Dictionary in nodes():
		var cx := float(n["x"])
		var cz := float(n["z"])
		var gx := -10.0
		while gx <= 10.0:
			var gz := -10.0
			while gz <= 10.0:
				var x := cx + gx
				var z := cz + gz
				if on_road(x, z, -0.3):
					var h0 := surface_height(x, z)
					for dv: Vector2 in [Vector2(0.25, 0.0), Vector2(0.0, 0.25)]:
						if on_road(x + dv.x, z + dv.y, -0.3) and on_road(x - dv.x, z - dv.y, -0.3):
							var j := absf(surface_height(x + dv.x, z + dv.y) - 2.0 * h0 + surface_height(x - dv.x, z - dv.y))
							if j > 0.02:
								steps += 1
							if j > worst:
								worst = j
								where = Vector2(x, z)
				gz += 1.25
			gx += 1.25
	if steps > 0:
		bad.append("mapplan: the road height steps at %d places round the junctions (worst %.3f m at %s)" % [steps, worst, str(where)])
	var off := 0
	var worst_pad := 0.0
	var worst_lot := ""
	for li in _lots.size():
		if _blevel[li] == 0:
			continue
		var want := _by[li] + PAD_LIFT
		for a in 5:
			for c in 5:
				var lx := _bhw[li] * (float(a) / 2.0 - 1.0)
				var lz := _bhd[li] * (float(c) / 2.0 - 1.0)
				var x := _bx[li] + lx * _bfz[li] + lz * _bfx[li]
				var z := _bz[li] - lx * _bfx[li] + lz * _bfz[li]
				var e := absf(height(x, z) - want)
				if e > worst_pad:
					worst_pad = e
					worst_lot = String((_lots[li] as Dictionary)["id"])
				if e > 0.01:
					off += 1
	if off > 0:
		bad.append("mapplan: %d points under building boxes are not level (worst %.3f m, lot %s)" % [off, worst_pad, worst_lot])
	print("[mapplan] smoothness: road steps round %d junctions: %d (worst %.3f m); building boxes off level: %d points (worst %.3f m)" % [nodes().size(), steps, worst, off, worst_pad])
	# every pad wins over the rim: no rim on a flat or its ramp (sampled every 10 m), and the land under a flat is level
	var rim_on := 0
	var flat_off := 0
	var worst_flat := 0.0
	for fl: PackedFloat32Array in _flats:
		var g := Rect2(fl[0], fl[1], fl[2] - fl[0], fl[3] - fl[1]).grow(fl[5])
		if _bounds.grow(-_rim).encloses(g):
			continue   # far from the edge: the rim cannot reach it
		var sx := g.position.x
		while sx <= g.end.x + 0.01:
			var sz := g.position.y
			while sz <= g.end.y + 0.01:
				if rim_dist(sx, sz) < _rim:
					rim_on += 1
				if sx >= fl[0] and sx <= fl[2] and sz >= fl[1] and sz <= fl[3] and road_dist(sx, sz) > 26.0 and water_dist(sx, sz) > 3.0:
					var e := absf(height(sx, sz) - fl[4])
					worst_flat = maxf(worst_flat, e)
					if e > 0.01:
						flat_off += 1
				sz += 10.0
			sx += 10.0
	if rim_on > 0 or flat_off > 0:
		bad.append("mapplan: the rim reaches %d points of a flat or its ramp; %d points of a flat are not level (worst %.3f m)" % [rim_on, flat_off, worst_flat])
	print("[mapplan] rim: %d pads near the edge squeeze it; rim on a flat or its ramp: %d points; flats off level: %d (worst %.3f m)" % [_rim_push.size(), rim_on, flat_off, worst_flat])
	return bad


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var txt := FileAccess.get_file_as_string(PATH)
	var parsed: Variant = JSON.parse_string(txt) if txt != "" else null
	if not (parsed is Dictionary):
		push_error("MapPlan: cannot read " + PATH)
		_d = {}
		_bounds = Rect2(-1500, -1050, 2900, 2050)
		return
	_d = parsed
	var b: Array = _d.get("bounds", [-1500, -1050, 1400, 1000])
	_bounds = Rect2(float(b[0]), float(b[1]), float(b[2]) - float(b[0]), float(b[3]) - float(b[1]))
	_rim = float(_d.get("rim", 110.0))
	var org: Array = _d.get("origin", [0.0, 0.0])
	_ox = float(org[0])
	_oz = float(org[1])
	var terr: Dictionary = _d.get("terrain", {})
	_datum = float(terr.get("datum", 0.0))
	var hm: Dictionary = terr.get("home", {})
	if not hm.is_empty():
		var hr: Array = hm["rect"]
		_home = PackedFloat32Array([float(hr[0]), float(hr[1]), float(hr[0]) + float(hr[2]), float(hr[1]) + float(hr[3]), float(hm.get("blend", 40.0))])
	_hills.clear()
	for hl: Array in (_d.get("terrain", {}) as Dictionary).get("hills", []):
		_hills.append(PackedFloat32Array([float(hl[0]), float(hl[1]), float(hl[2]), float(hl[3])]))
	for fl: Dictionary in _d.get("flats", []):
		var fr: Array = fl["rect"]
		_flats.append(PackedFloat32Array([float(fr[0]), float(fr[1]), float(fr[0]) + float(fr[2]), float(fr[1]) + float(fr[3]), float(fl["y"]), float(fl["blend"])]))
	_make_rim_push()
	_edges = _d.get("edges", [])
	_nodes.clear()
	for n: Dictionary in _d.get("nodes", []):
		_nodes[int(n["id"])] = n
	# road pieces
	for e: Dictionary in _edges:
		var c := road_class(String(e["cls"]))
		var hw := float(c.get("w", 8.0)) * 0.5
		var cor := hw + float(c.get("walk", 0.0)) + float(c.get("buffer", 0.0))
		var pts: Array = e["pts"]
		var s := 0.0
		for i in pts.size() - 1:
			var ax := float(pts[i][0])
			var az := float(pts[i][1])
			var bx := float(pts[i + 1][0])
			var bz := float(pts[i + 1][1])
			_add_piece(ax, az, float(pts[i][2]), bx, bz, float(pts[i + 1][2]), hw, cor, s, int(e["id"]))
			s += Vector2(ax, az).distance_to(Vector2(bx, bz))
		var sec := float(e["len"]) / maxf(float(c.get("cruise", 12.0)), 1.0) + 2.0
		for pair: Array in [[int(e["a"]), int(e["b"])], [int(e["b"]), int(e["a"])]]:
			if not _adj.has(pair[0]):
				_adj[pair[0]] = []
			(_adj[pair[0]] as Array).append([pair[1], int(e["id"]), sec])
	for ci: Dictionary in _d.get("circles", []):
		_add_piece(float(ci["x"]), float(ci["z"]), float(ci["y"]), float(ci["x"]), float(ci["z"]), float(ci["y"]), float(ci["r"]), float(ci["r"]) + 2.0, 0.0, -1)
	# lots
	_lots = _d.get("lots", [])
	for li in _lots.size():
		var l: Dictionary = _lots[li]
		_lot_by_id[String(l["id"])] = l
		var x0 := INF
		var z0 := INF
		var x1 := -INF
		var z1 := -INF
		for cn: Array in l["corners"]:
			x0 = minf(x0, float(cn[0]))
			x1 = maxf(x1, float(cn[0]))
			z0 = minf(z0, float(cn[1]))
			z1 = maxf(z1, float(cn[1]))
		for ix in range(floori((x0 - 9.0) / CELL), floori((x1 + 9.0) / CELL) + 1):
			for iz in range(floori((z0 - 9.0) / CELL), floori((z1 + 9.0) / CELL) + 1):
				var key := Vector2i(ix, iz)
				if not _lot_grid.has(key):
					_lot_grid[key] = []
				(_lot_grid[key] as Array).append(li)
		var bb: Dictionary = l["bld"]
		_bx.append(float(bb["x"]))
		_bz.append(float(bb["z"]))
		_bfx.append(float(l["face"][0]))
		_bfz.append(float(l["face"][1]))
		_bhw.append(float(bb["w"]) * 0.5)
		_bhd.append(float(bb["d"]) * 0.5)
		_by.append(float(l["y"]))
		_blevel.append(1 if bool(l.get("level", true)) else 0)
	# water
	var water: Dictionary = _d.get("water", {})
	var lake: Dictionary = water.get("lake", {})
	if not lake.is_empty():
		_lake = PackedFloat32Array([float(lake["c"][0]), float(lake["c"][1]), float(lake["rx"]), float(lake["rz"]), float(lake.get("y", 0.0))])
	for rv: Dictionary in water.get("rivers", []):
		var rp: Array = rv["pts"]
		for i in rp.size() - 1:
			var row := _wx0.size()
			var ax2 := float(rp[i][0])
			var az2 := float(rp[i][1])
			var bx2 := float(rp[i + 1][0])
			var bz2 := float(rp[i + 1][1])
			_wx0.append(ax2)
			_wz0.append(az2)
			_wx1.append(bx2)
			_wz1.append(bz2)
			_wy0.append(float(rp[i][2]) if (rp[i] as Array).size() > 2 else 0.0)
			_wy1.append(float(rp[i + 1][2]) if (rp[i + 1] as Array).size() > 2 else 0.0)
			_whalf.append(float(rv["w"]) * 0.5)
			var reach := WATER_REACH + float(rv["w"]) * 0.5
			for ix in range(floori((minf(ax2, bx2) - reach) / CELL), floori((maxf(ax2, bx2) + reach) / CELL) + 1):
				for iz in range(floori((minf(az2, bz2) - reach) / CELL), floori((maxf(az2, bz2) + reach) / CELL) + 1):
					var wkey := Vector2i(ix, iz)
					if not _wgrid.has(wkey):
						_wgrid[wkey] = []
					(_wgrid[wkey] as Array).append(row)
	for p: Dictionary in _d.get("places", []):
		_place_by_id[String(p["id"])] = p
	for ds: Dictionary in _d.get("districts", []):
		_district_poly.append([String(ds["id"]), _poly(ds["poly"])])
	for w: Dictionary in _d.get("wild", []):
		_wild_poly.append([String(w["id"]), _poly(w["poly"]), bool(w.get("predators", true))])


static func _poly(src: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q: Array in src:
		out.append(Vector2(float(q[0]), float(q[1])))
	return out


static func _add_piece(ax: float, az: float, ay: float, bx: float, bz: float, by: float, hw: float, cor: float, s: float, edge_id: int) -> void:
	var row := _sx0.size()
	_sx0.append(ax)
	_sz0.append(az)
	_sx1.append(bx)
	_sz1.append(bz)
	_sy0.append(ay)
	_sy1.append(by)
	_shw.append(hw)
	_scor.append(cor)
	_ss.append(s)
	_sedge.append(edge_id)
	for ix in range(floori((minf(ax, bx) - REACH) / CELL), floori((maxf(ax, bx) + REACH) / CELL) + 1):
		for iz in range(floori((minf(az, bz) - REACH) / CELL), floori((maxf(az, bz) + REACH) / CELL) + 1):
			var key := Vector2i(ix, iz)
			if not _grid.has(key):
				_grid[key] = []
			(_grid[key] as Array).append(row)


## Nearest road piece within reach: fills _q_i, _q_d (distance to the centre line; a corridor-relative choice:
## the piece whose corridor edge is nearest wins, so a wide road beats a narrow one a little further off), _q_t.
static func _near(x: float, z: float) -> bool:
	var key := Vector2i(floori(x / CELL), floori(z / CELL))
	if not _grid.has(key):
		_q_i = -1
		return false
	var best := INF
	var rows: Array = _grid[key]
	for r: int in rows:
		var ax := _sx0[r]
		var az := _sz0[r]
		var dx := _sx1[r] - ax
		var dz := _sz1[r] - az
		var l2 := dx * dx + dz * dz
		var t := 0.0
		if l2 > 0.000001:
			t = clampf(((x - ax) * dx + (z - az) * dz) / l2, 0.0, 1.0)
		var ex := x - (ax + dx * t)
		var ez := z - (az + dz * t)
		var d := sqrt(ex * ex + ez * ez)
		if d - _scor[r] < best:
			best = d - _scor[r]
			_q_i = r
			_q_d = d
			_q_t = t
	_q_best = best
	return best < REACH


static func _piece_info(r: int, d: float, t: float) -> Dictionary:
	var a := Vector3(_sx0[r], _sy0[r], _sz0[r])
	var b := Vector3(_sx1[r], _sy1[r], _sz1[r])
	var eid := _sedge[r]
	var e: Dictionary = _edges[eid] if eid >= 0 else {}
	return {"edge": eid, "name": String(e.get("name", "turning circle")), "cls": String(e.get("cls", "street")), "point": a.lerp(b, t), "dist": d,
		"s": _ss[r] + a.distance_to(b) * t, "dir": (b - a).normalized() if a.distance_to(b) > 0.001 else Vector3.FORWARD, "half": _shw[r]}


## Nearest road piece anywhere (slow: looks at every piece; for routes and addresses, not for per-frame use).
static func _nearest_slow(x: float, z: float) -> Dictionary:
	var best := INF
	var bi := -1
	var bt := 0.0
	for r in _sx0.size():
		if _sedge[r] < 0:
			continue
		var ax := _sx0[r]
		var az := _sz0[r]
		var dx := _sx1[r] - ax
		var dz := _sz1[r] - az
		var l2 := dx * dx + dz * dz
		var t := clampf(((x - ax) * dx + (z - az) * dz) / l2, 0.0, 1.0) if l2 > 0.000001 else 0.0
		var d := Vector2(x - (ax + dx * t), z - (az + dz * t)).length()
		if d < best:
			best = d
			bi = r
			bt = t
	return _piece_info(bi, best, bt) if bi >= 0 else {}


## The centre line of an edge between two distances along it (s0 > s1 runs backwards), as world points.
static func _edge_slice(e: Dictionary, s0: float, s1: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var pts: Array = e["pts"]
	var lo := minf(s0, s1)
	var hi := maxf(s0, s1)
	var s := 0.0
	for i in pts.size():
		var p := Vector3(float(pts[i][0]), float(pts[i][2]), float(pts[i][1]))
		if i > 0:
			var prev := Vector3(float(pts[i - 1][0]), float(pts[i - 1][2]), float(pts[i - 1][1]))
			var seg := Vector2(prev.x, prev.z).distance_to(Vector2(p.x, p.z))
			if seg > 0.0001:
				if lo > s and lo < s + seg:
					out.append(prev.lerp(p, (lo - s) / seg))
				if hi > s and hi < s + seg:
					out.append(prev.lerp(p, (hi - s) / seg))
			s += seg
		if s >= lo and s <= hi:
			out.append(p)
	if s0 > s1:
		out.reverse()
	return out


static func _nodes_of(type: String) -> Array:
	var out: Array = []
	for n: Dictionary in nodes():
		if String(n["type"]) == type:
			out.append(n)
	return out


static func _lot_of(id: String) -> Dictionary:
	_load()
	if _place_by_id.has(id):
		return lot(String((_place_by_id[id] as Dictionary)["lot"]))
	return lot(id)


## Distance from a point to a lot's rectangle (0 or less inside).
static func _lot_dist(l: Dictionary, x: float, z: float) -> float:
	var fx := float(l["face"][0])
	var fz := float(l["face"][1])
	var dx := x - float(l["x"])
	var dz := z - float(l["z"])
	var u := absf(dx * fz - dz * fx) - float(l["w"]) * 0.5
	var v := absf(dx * fx + dz * fz) - float(l["d"]) * 0.5
	if u <= 0.0 and v <= 0.0:
		return maxf(u, v)
	return Vector2(maxf(u, 0.0), maxf(v, 0.0)).length()


## Distance from a point to a lot's building box (0 inside).
static func _box_dist(l: Dictionary, x: float, z: float) -> float:
	var b: Dictionary = l["bld"]
	var fx := float(l["face"][0])
	var fz := float(l["face"][1])
	var dx := x - float(b["x"])
	var dz := z - float(b["z"])
	var u := absf(dx * fz - dz * fx) - float(b["w"]) * 0.5
	var v := absf(dx * fx + dz * fz) - float(b["d"]) * 0.5
	return Vector2(maxf(u, 0.0), maxf(v, 0.0)).length()


## Distance to the nearest water's edge (below 0 inside); fills _w_y with that water's ice height.
static func _water(x: float, z: float) -> float:
	var best := 1000.0
	_w_y = 0.0
	if _lake.size() == 5:
		var lx := (x - _lake[0]) / _lake[2]
		var lz := (z - _lake[1]) / _lake[3]
		best = (sqrt(lx * lx + lz * lz) - 1.0) * minf(_lake[2], _lake[3])
		_w_y = _lake[4]
	var key := Vector2i(floori(x / CELL), floori(z / CELL))
	if _wgrid.has(key):
		var rows: Array = _wgrid[key]
		for r: int in rows:
			var ax := _wx0[r]
			var az := _wz0[r]
			var dx := _wx1[r] - ax
			var dz := _wz1[r] - az
			var l2 := dx * dx + dz * dz
			var t := clampf(((x - ax) * dx + (z - az) * dz) / l2, 0.0, 1.0) if l2 > 0.000001 else 0.0
			var ex := x - (ax + dx * t)
			var ez := z - (az + dz * t)
			var d := sqrt(ex * ex + ez * ez) - _whalf[r]
			if d < best:
				best = d
				_w_y = lerpf(_wy0[r], _wy1[r], t)
	return best
