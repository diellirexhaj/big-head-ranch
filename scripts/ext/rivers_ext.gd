class_name RiversExt
extends RefCounted
## Feature seat "rivers": three rivers split the map into districts, every road crosses on a bridge.
## This file belongs to the rivers seat. The building work is in scripts/ext/rivers/.
## The game calls these functions through scripts/ext/ext.gd (class Ext) - do not edit the shared files.
## Everything here must give the SAME result on every player's PC (no randomness without a fixed seed).
##
## HOW THE GROUND IS CUT (safety first): the terrain is a 6 m grid, so a river bed is a list of grid points
## that are pushed down by DEPTH; the banks are simply the grid cells next to them. height_offset() returns
## exactly what the terrain mesh shows (same triangles), so anything placed with MapBuilder.height() sits on
## the visible ground. Grid points closer than (road half-width + 6 m) to any road are never pushed down:
## every road keeps solid, level ground under it, and the bridge is built around that causeway.

## false = the game behaves exactly as if this feature did not exist. Set true when it works.
const ON := true

const GRID := 6.0          # = MapBuilder.GRID
const HALF := 450.0        # = MapBuilder.HALF
const DEPTH := 0.9         # metres the bed lies under the old ground at its deepest (gentle: every car climbs out)
const WATER_Y := -0.4      # height of the water surface (the old ground is at about 0)
const BANK := GRID * (1.0 - (-WATER_Y) / DEPTH)   # metres of open water on the sloping bank cell (about 3.6)

## THE RIVERS. Every line lies on the 6 m ground grid (all numbers are multiples of 6) and was checked
## against every house, fence and prop of the finished map (--shot ext_rivers_scan).
## "runs": [core, [points...]] - grid points within `core` metres of the line are pushed down.
## core 0.5 = one row of deep points (about 7 m of open water), 3.5 = two rows (about 13 m).
const RIVERS := [
	{"name": "Mistletoe Creek", "label": Vector2(112, 162), "runs": [
		[0.5, [Vector2(12, 162), Vector2(144, 162)]],
	]},
]
## Water sheets in flow direction: [half-width of the sheet, half-width of the open water, [points...]].
## The sheet is wider than the water on purpose: its edges hide inside the banks.
const WATER := [
	[6.0, BANK, [Vector2(6, 162), Vector2(150, 162)]],
]
## Rock piles where a river comes out of the ground or leaves: [centre, half-width, river runs along x].
const HEADS := [
	[Vector2(9, 162), 6.0, true],
	[Vector2(147, 162), 6.0, true],
]
## Points that must be open water (rule check).
const WATER_CHECK := [Vector2(30, 162), Vector2(60, 162), Vector2(120, 162)]
## Roads this seat adds so a bridge has a road on both sides (none yet).
const OWN_ROADS := []
## Named bridges: crossing point (x, z) -> [name, style]. Any other road that crosses a river gets a
## "stone" (asphalt) or "wood" (dirt) bridge automatically.
const BRIDGES := {
	Vector2i(75, 162): ["Willow Bridge", "stone"],
}

## Second river, behind its own switch: Silverbell River between the old side of the map and the new city.
## Two rows of deep points (about 13 m of open water). Roads that cross it keep their ground and get a bridge.
const CITY := true
const CITY_RIVER := {"name": "Silverbell River", "label": Vector2(120, 279), "runs": [
	[3.5, [Vector2(-60, 279), Vector2(150, 279)]],
	[3.5, [Vector2(258, 279), Vector2(306, 279)]],
]}
const CITY_WATER := [
	[9.0, 3.0 + BANK, [Vector2(-66, 279), Vector2(156, 279)]],
	[9.0, 3.0 + BANK, [Vector2(252, 279), Vector2(312, 279)]],
]
## "culvert": in town the river ends at a stone headwall with an arched, grated culvert (it runs on under
## the streets), with a little weir and foam in front - not at a rock pile.
const CITY_HEADS := [
	[Vector2(-63, 279), 9.0, true, "culvert"],
	[Vector2(153, 279), 9.0, true, "culvert"],
	[Vector2(255, 279), 9.0, true, "culvert"],
	[Vector2(309, 279), 9.0, true, "culvert"],
]
const CITY_CHECK := [Vector2(0, 279), Vector2(120, 279), Vector2(270, 279)]
const CITY_BRIDGES := {
	Vector2i(295, 279): ["Grand Bridge", "grand"],
	Vector2i(75, 279): ["Riverside Bridge", "stone"],
}


## Third step, behind its own switch: LINK joins the two city stretches into one river that steps north
## around Farmstead 4 (x 190..245, z 265..320) in straight, grid-true pieces, so the old side and the new city are really separated.
## No road crosses the new middle part (checked with --shot ext_rivers_scan).
const LINK := false
const LINK_RIVER := {"name": "Silverbell River", "label": Vector2(120, 279), "runs": [
	[3.5, [Vector2(-60, 279), Vector2(153, 279), Vector2(153, 255), Vector2(261, 255), Vector2(261, 279), Vector2(306, 279)]],
]}
const LINK_WATER := [
	[9.0, 3.0 + BANK, [Vector2(-66, 279), Vector2(153, 279), Vector2(153, 255), Vector2(261, 255), Vector2(261, 279), Vector2(312, 279)]],
]
const LINK_HEADS := [
	[Vector2(-63, 279), 9.0, true, "culvert"],
	[Vector2(309, 279), 9.0, true, "culvert"],
]
const LINK_CHECK := [Vector2(0, 279), Vector2(120, 279), Vector2(153, 267), Vector2(200, 255), Vector2(261, 267), Vector2(270, 279)]


static func rivers() -> Array:
	if CITY and LINK:
		return RIVERS + [LINK_RIVER]
	return RIVERS + [CITY_RIVER] if CITY else RIVERS


static func water() -> Array:
	if CITY and LINK:
		return WATER + LINK_WATER
	return WATER + CITY_WATER if CITY else WATER


static func heads() -> Array:
	if CITY and LINK:
		return HEADS + LINK_HEADS
	return HEADS + CITY_HEADS if CITY else HEADS


static func checks() -> Array:
	if CITY and LINK:
		return WATER_CHECK + LINK_CHECK
	return WATER_CHECK + CITY_CHECK if CITY else WATER_CHECK


static func bridges() -> Dictionary:
	var d := BRIDGES.duplicate()
	if CITY:
		d.merge(CITY_BRIDGES)
	return d


const Build := preload("res://scripts/ext/rivers/river_build.gd")

static var _nodes: Dictionary = {}     # grid point key -> metres (negative) the point is pushed down
static var _boxes: Array[Rect2] = []   # quick reject: one box per river piece
static var _prepared := false
static var _cross: Array = []
static var _cross_done := false


static func _key(ix: int, iz: int) -> int:
	return ix * 4096 + iz


## Every road that must stay on solid ground.
static func dam_roads() -> Array:
	return MapBuilder.side_roads()


static func _on_causeway(p: Vector2, roads: Array) -> bool:
	for sr: Array in roads:
		var a: Vector2 = sr[0][0]
		var b: Vector2 = sr[0][1]
		var straight := is_equal_approx(a.x, b.x) or is_equal_approx(a.y, b.y)
		var lim := float(sr[1]) * 0.5 + (GRID if straight else GRID * 1.42)
		if MapBuilder._seg_dist(p, a, b) < lim - 0.01:
			return true
	# the ring road and the main road (no river comes near them today; this keeps it that way)
	if MapBuilder._dist_loop(p) < MapBuilder.ROAD_W * 0.5 + GRID * 1.42 or MapBuilder._dist_main(p) < MapBuilder.ROAD_W * 0.5 + GRID:
		return true
	return false


static func _segments() -> Array:
	var out: Array = []   # rows [a, b, core]
	for r: Dictionary in rivers():
		for run: Array in r["runs"]:
			var pts: Array = run[1]
			for i in pts.size() - 1:
				out.append([pts[i], pts[i + 1], float(run[0])])
	return out


static func _prepare() -> void:
	if _prepared:
		return
	_prepared = true
	var roads := dam_roads()
	for sg: Array in _segments():
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		var core: float = sg[2]
		var lo := Vector2(minf(a.x, b.x) - core, minf(a.y, b.y) - core)
		var hi := Vector2(maxf(a.x, b.x) + core, maxf(a.y, b.y) + core)
		_boxes.append(Rect2(lo, hi - lo).grow(GRID + 0.5))
		for ix in range(ceili((lo.x + HALF) / GRID), floori((hi.x + HALF) / GRID) + 1):
			for iz in range(ceili((lo.y + HALF) / GRID), floori((hi.y + HALF) / GRID) + 1):
				var p := Vector2(ix * GRID - HALF, iz * GRID - HALF)
				if MapBuilder._seg_dist(p, a, b) > core + 0.01:
					continue
				if _on_causeway(p, roads):
					continue
				_nodes[_key(ix, iz)] = -DEPTH


## Ground kept flat and free of forest: Array of Rect2 (x, z, width, depth) in metres.
static func flat_rects() -> Array:
	var out: Array = []
	for sg: Array in _segments():
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y))
		var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y))
		out.append(Rect2(lo, hi - lo).grow(float(sg[2]) + GRID + 2.0))
	return out


## Extra roads: rows [[from, to], width, surface]. Only roads a bridge needs and nobody else builds.
static func roads() -> Array:
	return OWN_ROADS


## Names on the paper map: rows [name, Vector2(x, z), kind].
static func places() -> Array:
	var out: Array = []
	for r: Dictionary in rivers():
		out.append([String(r["name"]), r["label"] as Vector2, "poi"])
	for c: Dictionary in crossings():
		out.append([String(c["name"]), c["pos"] as Vector2, "poi"])
	return out


## Metres added to the ground height at (x, z). Exactly the shape the terrain mesh shows.
static func height_offset(x: float, z: float) -> float:
	if not _prepared:
		_prepare()
	var p := Vector2(x, z)
	var hit := false
	for r: Rect2 in _boxes:
		if r.has_point(p):
			hit = true
			break
	if not hit:
		return 0.0
	var fx := (x + HALF) / GRID
	var fz := (z + HALF) / GRID
	var ix := floori(fx)
	var iz := floori(fz)
	var u := fx - float(ix)
	var v := fz - float(iz)
	var a: float = _nodes.get(_key(ix, iz), 0.0)
	var b: float = _nodes.get(_key(ix + 1, iz), 0.0)
	var c: float = _nodes.get(_key(ix, iz + 1), 0.0)
	var d: float = _nodes.get(_key(ix + 1, iz + 1), 0.0)
	# same two triangles per cell as MapBuilder._build_ground (diagonal from x+1 to z+1)
	if u + v <= 1.0:
		return a + (b - a) * u + (c - a) * v
	return d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)


## For other seats: true where the point is in open river water (not on a bridge, not on the bank).
static func in_water(x: float, z: float) -> bool:
	return height_offset(x, z) < WATER_Y


## Metres of water over the bed at (x, z); 0.0 on dry land. At most about 1.15 m: players wade, cars drive out.
static func water_depth(x: float, z: float) -> float:
	return maxf(0.0, WATER_Y - height_offset(x, z))


## Every place where a road crosses a river: rows {pos: Vector2, river: Vector2 (unit, along the water),
## hw: road half-width, surface, foot: half-width of the cut ground, block: half-width of the bridge along
## the river, name, style}. Found from the road list, so roads added by other seats get a bridge too.
static func crossings() -> Array:
	if _cross_done:
		return _cross
	_cross_done = true
	_prepare()
	for sg: Array in _segments():
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		var core: float = sg[2]
		var dir := (b - a).normalized()
		for sr: Array in dam_roads():
			var ra: Vector2 = sr[0][0]
			var rb: Vector2 = sr[0][1]
			if not (is_equal_approx(ra.x, rb.x) or is_equal_approx(ra.y, rb.y)):
				continue   # slanted roads keep their causeway but get no bridge (none cross today)
			var hitv: Variant = Geometry2D.segment_intersects_segment(a, b, ra, rb)
			if hitv == null:
				continue
			var pos: Vector2 = (hitv as Vector2).snappedf(0.01)   # exact numbers: other seats compare positions
			var seen := false
			for c: Dictionary in _cross:
				if (c["pos"] as Vector2).distance_to(pos) < 4.0:
					seen = true
			if seen:
				continue
			# how far the solid causeway reaches along the river (to the first deep grid point)
			var reach := 0.0
			for s: float in [-1.0, 1.0]:
				var t := 1.0
				while t < 40.0 and height_offset(pos.x + dir.x * s * t, pos.y + dir.y * s * t) > -DEPTH + 0.01:
					t += 1.0
				reach = maxf(reach, t)
			var surface := String(sr[2])
			var info: Array = bridges().get(Vector2i(roundi(pos.x), roundi(pos.y)), ["Old Mill Bridge" if surface == "dirt" else "Stone Bridge", "wood" if surface == "dirt" else "stone"])
			_cross.append({
				"pos": pos, "river": dir, "hw": float(sr[1]) * 0.5, "surface": surface,
				"foot": core + GRID - 0.5 if core > 1.0 else GRID,
				"block": reach - GRID + (GRID - BANK) + 0.7,
				"name": String(info[0]), "style": String(info[1]),
			})
	return _cross


## Build the place. Called once per world, after the base map. root is the World node.
static func build(root: Node3D) -> void:
	Build.build(root)


## Host only. Nothing to ask the host for: rivers have no changing state.
static func handle(_peer: int, _action: String, _args: Array) -> bool:
	return false


static func state() -> Dictionary:
	return {}


static func apply_state(_d: Dictionary) -> void:
	pass


## Rule checks for the unit tests: a list of failure texts, empty = all good.
static func selftest() -> Array:
	var fails: Array = []
	_prepare()
	if _nodes.size() < 15:
		fails.append("rivers: only %d deep grid points" % _nodes.size())
	# 1. every road keeps level ground: centre line and both edges, every 2 m
	for sr: Array in dam_roads():
		var a: Vector2 = sr[0][0]
		var b: Vector2 = sr[0][1]
		var hw := float(sr[1]) * 0.5
		var dir := (b - a).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var n := int(a.distance_to(b) / 2.0) + 1
		var bad := 0
		for i in n + 1:
			var p := a.lerp(b, float(i) / float(n))
			for s: float in [-1.0, 0.0, 1.0]:
				var q := p + nrm * hw * s
				if absf(height_offset(q.x, q.y)) > 0.001:
					bad += 1
		if bad > 0:
			fails.append("rivers: road %s -> %s has %d carved points" % [a, b, bad])
	for i in 200:
		var lp := MapBuilder.loop_point(float(i) / 200.0 * TAU)
		if absf(height_offset(lp.x, lp.y)) > 0.001:
			fails.append("rivers: ring road carved at %s" % lp)
			break
	# 2. water where it should be, dry bridges
	for w: Vector2 in checks():
		if not in_water(w.x, w.y):
			fails.append("rivers: no water at %s" % w)
	var names: Array = []
	for c: Dictionary in crossings():
		var cp: Vector2 = c["pos"]
		names.append(String(c["name"]))
		if in_water(cp.x, cp.y) or absf(height_offset(cp.x, cp.y)) > 0.001:
			fails.append("rivers: bridge %s is not on solid ground" % c["name"])
		if float(c["block"]) < float(c["hw"]) + 2.0 or float(c["block"]) > 16.0:
			fails.append("rivers: bridge %s has an odd width %.1f" % [c["name"], float(c["block"])])
	for v: Array in bridges().values():
		if not names.has(String(v[0])):
			fails.append("rivers: bridge missing: %s" % v[0])
	# 3. never deeper than a car can drive out of, never a wall
	var deepest := 0.0
	var steepest := 0.0
	for k: int in _nodes:
		deepest = minf(deepest, float(_nodes[k]))
	steepest = rad_to_deg(atan(-deepest / GRID))
	if deepest < -1.0 or steepest > 9.0:
		fails.append("rivers: bed too deep or bank too steep (%.2f m, %.1f deg)" % [deepest, steepest])
	# 4. no deep point inside an existing district
	for k: int in _nodes:
		var p := Vector2(float(k / 4096) * GRID - HALF, float(k % 4096) * GRID - HALF)
		for r: Rect2 in MapBuilder.EXTRA_FLAT + [MapBuilder.RANCH, MapBuilder.TOWN]:
			if r.grow(-0.01).has_point(p):
				fails.append("rivers: deep point %s lies inside district %s" % [p, r])
	return fails


## Screenshot helper: `--shot ext_rivers` (day tour), `ext_rivers_night`, `ext_rivers_test` (rule checks).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await Build.shot(mode, main, player)
