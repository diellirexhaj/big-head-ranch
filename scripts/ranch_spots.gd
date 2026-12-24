class_name RanchSpots
extends RefCounted
## ONE table of every spot on the player's ranch (the home base where every game starts).
## All ranch code reads its positions from here (MapBuilder.HOUSE_POS / BED_POS / PENS ... are aliases of these),
## so moving something = changing one line here. x = east(+)/west(-), z = south(+)/north(-), metres.
##
## Layout V2 ("cosy clearing"): the ranch is a clearing in the woods, ringed by a dense belt of firs and pines
## (3-4 rows, fixed seed) with a rail fence along it, open only at the entrance from the road (east, z = 0) and
## at a small back gate (west) with a trail. Inside: carved gate arch -> gravel drive -> yard with the lit
## Christmas tree and the well -> farmhouse with porch (north-west), barn + storage apron (south-west),
## pens grouped south of the yard with troughs and shelters, a tidy plot block in four beds with paths
## (north), tree lot + orchard row along the north fence, tool shed, parking pad by the drive (south-east).
## V2 = false gives back the old layout (no tree belt, pens by the barn doors).

const V2 := true

# ------------------------------------------------------------------ the land
const AREA := Rect2(-268, -58, 100, 116)           # cleared ranch land inside the fence (x -268..-168, z -58..58)
const GATE := Vector3(-168, 0, 0)                  # the drive meets the public road here (east side)
const ARCH_X := -170.0 if V2 else -177.0           # x of the carved gate arch over the drive
const BACK_GATE := Vector3(-268, 0, 0)             # small gate in the west fence, trail into the woods
const ENTRANCE_HALF := 7.0                         # the east fence is open for |z| < this
const BACK_GATE_HALF := 2.2                        # the west fence is open for |z| < this

# ------------------------------------------------------------------ buildings and work spots
const HOUSE := Vector3(-246, 0, -32)               # farmhouse, door + porch face east (+x)
const BED := Vector3(-238, 0, -32)                 # camp bed on the porch deck (sleep)
const BARN := Vector3(-250, 0, 30)                 # barn, doors face east (+x)
const STORAGE := Vector3(-240, 0, 30)              # park in front of the barn doors: unload / pack produce
const STAND := Vector3(-176, 0, -12)               # Ranch Stand (sell produce), just inside the gate, north of the drive
const GATE_STALL := Vector3(-175, 0, 13)           # free spot reserved for a goods stall at the gate (south of the drive)
const SPAWN := Vector3(-198, 0, -6)                # players appear on a 3 m ring around this (north edge of the drive)
const YARD_C := Vector2(-225, 0)                   # centre of the gravel yard with the ranch Christmas tree
const YARD_R := 10.5
const WELL := Vector3(-237, 0, -8) if V2 else Vector3(-206, 0, -17)
const SHED := Vector3(-197, 0, -36)                # tool shed east of the plots, door faces west (V2 only)
const HAY := Vector3(-257, 0, 14)                  # hay stack north-west of the barn (V2)
const WOODPILE := Vector3(-238.5, 0, -41)          # firewood by the house

# ------------------------------------------------------------------ pens (ids are stable: saves and Game.pen_of use them)
const PENS := {
	"cow": Rect2(-236, 20, 17, 16),
	"pig": Rect2(-214, 22, 12, 12),
	"chicken": Rect2(-214, 40, 11, 11),
} if V2 else {
	"cow": Rect2(-238, 20, 16, 16),
	"pig": Rect2(-218, 22, 12, 12),
	"chicken": Rect2(-202, 22, 12, 12),
}
## Where the tutorial / task arrow points for "feed the animals" (in front of the cow trough).
const FEED_HINT := Vector2(-234, 17.5) if V2 else Vector2(-236, 17.5)

# ------------------------------------------------------------------ crop plots (24 field plots + 12 tree-lot plots; ids stable)
const FIELD_ORIGIN := Vector3(-220, 0, -46) if V2 else Vector3(-226, 0, -44)   # (+8, +8) = middle of the field
const PLOT_STEP := 2.7
const PLOT_GAP := 1.8                              # gravel path between the four beds
const PLOT_X0 := -219.6
const PLOT_Z0 := -42.9
const TREELOT_ORIGIN := Vector3(-226, 0, -55)
const ORCHARD := [Vector2(-197, -53), Vector2(-191, -53), Vector2(-185, -53), Vector2(-179, -53), Vector2(-194, -48.5), Vector2(-188, -48.5), Vector2(-182, -48.5)]

# ------------------------------------------------------------------ vehicles: the parking pad by the drive
const PAD := Rect2(-191, 5, 10, 52)
const PARKING := [
	[Vector3(-186, 1.0, 10), -PI * 0.5], [Vector3(-186, 1.0, 17), -PI * 0.5], [Vector3(-186, 1.0, 24), -PI * 0.5],
	[Vector3(-186, 1.0, 31), -PI * 0.5], [Vector3(-186, 1.0, 52), -PI * 0.5], [Vector3(-186, 1.0, 37), -PI * 0.5],
	[Vector3(-186, 1.0, 45), -PI * 0.5],
] if V2 else [
	[Vector3(-186, 1.0, 10), -PI * 0.5], [Vector3(-186, 1.0, 17), -PI * 0.5], [Vector3(-186, 1.0, 24), -PI * 0.5],
	[Vector3(-186, 1.0, 31), -PI * 0.5], [Vector3(-200, 1.0, 48), 0.0], [Vector3(-186, 1.0, 37), -PI * 0.5],
	[Vector3(-186, 1.0, 45), -PI * 0.5],
]

# ------------------------------------------------------------------ gravel footpaths (polylines, 2.8 m wide)
const PATHS := [
	[Vector2(-229, -9), Vector2(-234, -18), Vector2(-238.5, -27)],                     # yard -> porch
	[Vector2(-232, 9), Vector2(-238.5, 16.5), Vector2(-240, 24)],                       # yard -> barn doors
	[Vector2(-217, -7), Vector2(-212, -18), Vector2(-212, -31)],                        # yard -> plots
	[Vector2(-240, 16.5), Vector2(-196.5, 16.5)],                                       # along the pen fronts
	[Vector2(-216.5, 9), Vector2(-216.5, 54)],                                          # lane between the pens
	[Vector2(-216.5, 37), Vector2(-196.5, 37)],                                         # to the chicken trough
	[Vector2(-196.5, 4), Vector2(-196.5, 54)],                                          # pens <-> parking pad
	[Vector2(-236, 0), Vector2(-268, 0)],                                               # yard -> back gate
	[Vector2(-191, -4), Vector2(-191, -31), Vector2(-195, -36), Vector2(-195, -47)],    # drive -> shed + orchard
	[Vector2(-202, -38), Vector2(-195, -38)],                                           # plots -> shed
]
## Paths inside the plot block (narrower, between the four beds).
const FIELD_PATHS := [
	[Vector2(-211.95, -45.5), Vector2(-211.95, -31.0)],
	[Vector2(-222.0, -37.95), Vector2(-202.0, -37.95)],
]
## Dirt trail from the back gate into the woods.
const TRAIL := [Vector2(-268, 0), Vector2(-282, 3), Vector2(-296, -2), Vector2(-312, 3), Vector2(-326, -1)]

# ------------------------------------------------------------------ tree belt
const BELT_SEED := 2512
const BELT_IN := 2.6          # first row this far outside the fence
const BELT_STEP := 4.1        # row spacing (and spacing along a row)
const BELT_ROWS := 3          # rows on the north, south and east sides (the west side gets one more)
## Groves of trees inside the fence corners and along the west fence, so the clearing has a soft, organic edge.
const GROVES := [
	Rect2(-267, -57, 12, 15),    # north-west, behind the house
	Rect2(-267, 42, 14, 15),     # south-west, behind the barn
	Rect2(-267, -24, 6, 18),     # along the west fence (north of the back gate path)
	Rect2(-267, 6, 6, 11),       # along the west fence (south of the back gate path)
	Rect2(-172.5, -57, 4, 37),   # north-east strip inside the fence
	Rect2(-177, 22, 8, 35),      # south-east, between the parking pad and the fence
]


## Small groups of trees that step into the open ground (2-4 trees around each point).
const GROUPS := [Vector2(-247, -13), Vector2(-249, 12), Vector2(-227, -22), Vector2(-206, -14), Vector2(-228, 47), Vector2(-176, -41)]
## Little frozen pond with a jetty in the north-east corner (centre, radius).
const POND := Vector3(-181, 0, -27)
const POND_R := 5.0


## World position of crop plot i (0..23 field, 24..35 tree lot).
static func plot(i: int) -> Vector3:
	if i < 24:
		var col := i % 6
		var row := i / 6
		if not V2:
			return Vector3(-221.0 + col * 2.6, 0.0, -42.0 + row * 2.6)
		return Vector3(PLOT_X0 + col * PLOT_STEP + (PLOT_GAP if col >= 3 else 0.0), 0.0,
			PLOT_Z0 + row * PLOT_STEP + (PLOT_GAP if row >= 2 else 0.0))
	var j := i - 24
	return Vector3(-224.0 + (j % 6) * 4.0, 0.0, -54.0 + (j / 6) * 4.5)


## The four soil beds of the field (3 x 2 plots each).
static func field_beds() -> Array:
	var out: Array = []
	for bx in 2:
		for bz in 2:
			var a := plot(bz * 12 + bx * 3)
			var b := plot(bz * 12 + bx * 3 + 8)
			out.append(Rect2(a.x - 1.5, a.z - 1.5, b.x - a.x + 3.0, b.z - a.z + 3.0))
	return out


## Parking slot i of the ranch vehicles: [position, yaw].
static func parking(i: int) -> Array:
	return PARKING[clampi(i, 0, PARKING.size() - 1)]


## Solid things that must stay clear (no placed decorations, no parked cars, no trees). Paths and the open yard
## are NOT in here: lanterns and trees along a path or in the yard are exactly what players decorate with.
static func keep_out() -> Array:
	var out: Array = [
		Rect2(-253, -39, 16, 14),     # house + porch deck
		Rect2(-259, 22, 15, 16),      # barn
		Rect2(-244, 26, 6, 8),        # storage pallet in front of the barn doors
		Rect2(YARD_C.x - 4, YARD_C.y - 4, 8, 8),   # Christmas tree island in the yard
		Rect2(-226, -57, 24, 10),     # tree lot
		Rect2(-200, -55, 27, 8),      # orchard row
		PAD.grow(0.5),
		Rect2(STAND.x - 4, STAND.z - 4, 8, 8),
		Rect2(GATE_STALL.x - 4, GATE_STALL.z - 4, 8, 8),
		Rect2(SHED.x - 3.5, SHED.z - 3.5, 7, 7),
		Rect2(WELL.x - 2.5, WELL.z - 2.5, 5, 5),
		Rect2(POND.x - POND_R - 1.0, POND.z - POND_R - 1.0, POND_R * 2.0 + 2.0, POND_R * 2.0 + 2.0),
		Rect2(WOODPILE.x - 2.0, WOODPILE.z - 3.0, 4, 5),   # firewood by the house
		Rect2(-247, 37, 9, 6),        # hay and crates south of the barn
		Rect2(HAY.x - 1, HAY.z - 1, 6, 4),
		Rect2(-221, -30, 6, 4),       # pallet + crate by the plots
		Rect2(-212, 8, 7, 4),         # snowman + sled
		Rect2(-185, -17, 4, 5),       # market cart by the stand
	]
	for b in field_beds():
		out.append((b as Rect2).grow(0.6))
	for p in PENS:
		out.append((PENS[p] as Rect2).grow(1.0))
	return out


## True when a circle of radius r at (x, z) would stand on a pen, plot bed, building, the parking pad or another ranch spot.
## Is this spot ranch land (where the ranch may build, fence and farm)? `margin` keeps that far inside the
## edge. THE one question for "may I build here" - the land seat widens it when wild land is cleared:
## the old ranch plus every claimed parcel (scripts/ext/land_ext.gd), the same answer on every PC.
static func is_land(x: float, z: float, margin: float = 0.0) -> bool:
	if LandExt.ON:
		return LandExt.is_land(x, z, margin)
	return AREA.grow(-margin).has_point(Vector2(x, z))


static func blocked(x: float, z: float, r: float = 0.5) -> bool:
	if not V2:
		return false
	var p := Vector2(x, z)
	for rc in keep_out():
		if (rc as Rect2).grow(r).has_point(p):
			return true
	return false


## True when (x, z) is within r of a gravel path, the drive or the back-gate trail.
static func on_path(x: float, z: float, r: float = 0.5) -> bool:
	var p := Vector2(x, z)
	if Rect2(-216, -5, 48, 10).grow(r).has_point(p):
		return true
	for pth in PATHS + [TRAIL]:
		for i in (pth as Array).size() - 1:
			if _seg_dist(p, pth[i], pth[i + 1]) < 1.4 + r:
				return true
	return false


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Tree belt around the clearing: Array of [Vector2 position, float scale, int kind] (kind 0-2 firs/pines,
## 3 round tree, 4 bare birch). Organic: trees stand by distance to a ROUNDED outline (superellipse, corners
## pulled in ~30 %), pushed in and out by low-frequency noise (+-8 m, ~40 m wavelength) so the belt is 2-6 rows
## deep with bays; clumps of 4-8 trees step into the clearing. Same on every PC (fixed seed).
static func belt_trees() -> Array:
	var out: Array = []
	if not V2:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = BELT_SEED
	var edge := FastNoiseLite.new()
	edge.seed = BELT_SEED
	edge.frequency = 0.025
	edge.fractal_octaves = 1
	var c := AREA.get_center()
	var ha := AREA.size * 0.5 + Vector2(2.0, 2.0)
	# sample the superellipse finely, then walk it in ~3.3 m steps
	var pts: Array = []
	var n := 1600
	for i in n:
		var t := float(i) / float(n) * TAU
		var ct := cos(t)
		var s_t := sin(t)
		pts.append(c + Vector2(ha.x * signf(ct) * pow(absf(ct), 0.5), ha.y * signf(s_t) * pow(absf(s_t), 0.5)))
	var acc := 0.0
	var next := 0.0
	const SIZES := [0.8, 1.0, 1.3]
	for i in n:
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[(i + 1) % n]
		acc += p0.distance_to(p1)
		if acc < next:
			continue
		next = acc + 3.3 * rng.randf_range(0.85, 1.15)
		var tang := (p1 - p0).normalized()
		var outv := Vector2(tang.y, -tang.x)
		if outv.dot(p0 - c) < 0.0:
			outv = -outv
		var push := edge.get_noise_1d(acc) * 8.0                       # + = forest steps back (bay), - = steps in
		var rows := 2 + int(round((edge.get_noise_1d(acc * 1.3 + 500.0) + 1.0) * 2.0))   # 2..6
		for row in rows:
			var d := push + row * 3.3 + rng.randf_range(-0.8, 0.8) - 1.0
			var p := p0 + outv * d + tang * (rng.randf_range(-1.0, 1.0) + (1.6 if row % 2 else 0.0))
			var sc: float = SIZES[rng.randi_range(0, 2)] * rng.randf_range(0.92, 1.08)
			var kind := rng.randi_range(0, 3)
			if row == 0 and rng.randf() < 0.3:
				kind = 4                                                     # bare birches at the forest edge
			if _belt_ok(p):
				out.append([p, sc, kind])
	# clumps of 4-8 trees that step into the clearing
	for g: Vector2 in GROUPS:
		var k := rng.randi_range(4, 8)
		for i in k:
			var q := g + Vector2(rng.randf_range(-4.0, 4.0), rng.randf_range(-4.0, 4.0))
			var kk := 4 if i == 0 else rng.randi_range(0, 3)
			if not blocked(q.x, q.y, 1.6) and not on_path(q.x, q.y, 1.6) and q.distance_to(Vector2(SPAWN.x, SPAWN.z)) > 7.0:
				out.append([q, SIZES[rng.randi_range(0, 2)] * 0.8, kk])
	return out


static func _belt_ok(p: Vector2) -> bool:
	# the entrance: keep the road, the arch and its verges clear
	if p.x > AREA.end.x - 26.0 and absf(p.y) < ENTRANCE_HALF + 5.0:
		return false
	# the back gate trail
	for i in TRAIL.size() - 1:
		if _seg_dist(p, TRAIL[i], TRAIL[i + 1]) < 3.6:
			return false
	# public roads east of the ranch, the neighbours' fields north and south, the tree farm to the west
	if p.x > -157.5 or absf(p.y) > 74.0 or p.x < -290.0:
		return false
	if AREA.has_point(p):
		# trees that step inside the fence keep clear of every ranch spot, prop, path and the parking pad
		if blocked(p.x, p.y, 1.8) or on_path(p.x, p.y, 2.0) or p.distance_to(Vector2(SPAWN.x, SPAWN.z)) < 7.0:
			return false
		if p.distance_to(YARD_C) < 18.0:
			return false
	return true


static func a_end_x() -> float:
	return AREA.end.x


static func _near_fence(p: Vector2, d: float) -> bool:
	return p.x < AREA.position.x + d or p.x > AREA.end.x - d or p.y < AREA.position.y + d or p.y > AREA.end.y - d


## Rule checks (empty = pass). Called by RanchSpots-aware tests.
static func selftest() -> Array:
	var f: Array = []
	var big := {"house": Rect2(-253, -39, 16, 14), "barn": Rect2(-259, 20, 21, 20), "yard": Rect2(-237, -12, 24, 24),
		"treelot": Rect2(-226, -57, 24, 10), "orchard": Rect2(-200, -55, 27, 8), "pad": PAD, "shed": Rect2(SHED.x - 3.5, SHED.z - 3.5, 7, 7),
		"stand": Rect2(STAND.x - 4, STAND.z - 4, 8, 8), "stall": Rect2(GATE_STALL.x - 4, GATE_STALL.z - 4, 8, 8)}
	for p in PENS:
		big["pen_" + p] = PENS[p]
	var bi := 0
	for b in field_beds():
		big["bed%d" % bi] = b
		bi += 1
	var keys := big.keys()
	for i in keys.size():
		var ri: Rect2 = big[keys[i]]
		if not AREA.encloses(ri):
			f.append("ranch spot %s sticks out of the ranch land" % keys[i])
		for j in range(i + 1, keys.size()):
			if ri.intersects(big[keys[j]] as Rect2):
				f.append("ranch spots overlap: %s and %s" % [keys[i], keys[j]])
	for i in 24:
		var pp := plot(i)
		var inside := false
		for b in field_beds():
			inside = inside or (b as Rect2).has_point(Vector2(pp.x, pp.z))
		if not inside:
			f.append("plot %d is not on a soil bed" % i)
	for i in 36:
		for j in range(i + 1, 36):
			if plot(i).distance_to(plot(j)) < 2.4:
				f.append("plots %d and %d overlap" % [i, j])
	for i in PARKING.size():
		var pk: Vector3 = PARKING[i][0]
		if not PAD.has_point(Vector2(pk.x, pk.z)):
			f.append("parking slot %d is off the pad" % i)
	for p in PENS:
		var r: Rect2 = PENS[p]
		var trough := Vector2(r.position.x + 2.0, r.position.y - 0.6)
		for q in PENS:
			if q != p and (PENS[q] as Rect2).has_point(trough):
				f.append("trough of %s is inside pen %s" % [p, q])
	if blocked(SPAWN.x, SPAWN.z, 3.0):
		f.append("players would spawn inside a ranch spot")
	var trees := belt_trees()
	if V2 and trees.size() < 150:
		f.append("tree belt too thin: %d trees" % trees.size())
	for t in trees:
		var tp: Vector2 = t[0]
		if AREA.has_point(tp) and (blocked(tp.x, tp.y, 1.0) or on_path(tp.x, tp.y, 1.0)):
			f.append("tree on a path or ranch spot at %s" % tp)
			break
		if tp.distance_to(Vector2(SPAWN.x, SPAWN.z)) < 6.0:
			f.append("tree on the spawn ring at %s" % tp)
			break
		if absf(tp.y) < ENTRANCE_HALF + 2.0 and tp.x > AREA.end.x - 26.0:
			f.append("tree blocks the entrance at %s" % tp)
			break
	if belt_trees().size() != trees.size():
		f.append("tree belt is not deterministic")
	return f


## Old saves: true when a car stands where the newer layout has a pen, plot bed or building (it goes back to a parking slot).
static func vehicle_stuck(x: float, z: float) -> bool:
	if not V2 or not AREA.has_point(Vector2(x, z)):
		return false
	var hard: Array = [Rect2(-253, -39, 16, 14), Rect2(-259, 22, 15, 16), Rect2(-226, -57, 24, 10), Rect2(-200, -55, 27, 8),
		Rect2(SHED.x - 3, SHED.z - 3, 6, 6), Rect2(WELL.x - 2, WELL.z - 2, 4, 4), Rect2(YARD_C.x - 4.5, YARD_C.y - 4.5, 9, 9)]
	for b in field_beds():
		hard.append((b as Rect2).grow(1.0))
	for p in PENS:
		hard.append((PENS[p] as Rect2).grow(1.5))
	for rc in hard:
		if (rc as Rect2).has_point(Vector2(x, z)):
			return true
	return false


# --- map seat --- the ranch on the new map (`-- --newmap`, data/map_plan.json "ranch", docs/full/GAME_DESIGN.md 7.1).
# The plan puts today's ranch on its giant plot unchanged: gate at (-168, 0), the home clearing level at height 0,
# so every constant above stays true there. These functions answer the NEW questions (the whole plot, its named
# meadows, the design's named spots) from the plan when the new map is on, and from today's ranch otherwise.
const ZONE_NAMES := {"yard": "Home Yard", "parcels": "Wild Parcels", "barn_meadow": "Barn Meadow", "fields": "North Fields",
	"hill_top": "Hill Top", "woodlot": "Woodlot", "west_meadow": "West Meadow", "creek_pasture": "Creek Pasture",
	"pond": "Duck Pond", "far_meadow": "Far Meadow"}


## Will: give the ranch land as a rectangle (x, z): the whole plot (400 x 340 m) on the new map, the fenced
## clearing (AREA) on today's map.
static func land() -> Rect2:
	return MapPlan.ranch_plot() if MapPlan.on() else AREA


## Will: say whether a point lies on the ranch land (land(), shrunk by margin).
static func on_land(x: float, z: float, margin: float = 0.0) -> bool:
	return land().grow(-margin).has_point(Vector2(x, z))


## Will: give a named zone of the ranch as a rectangle: "yard" (the home clearing), "barn_meadow", "fields",
## "hill_top", "woodlot", "west_meadow", "creek_pasture", "pond", "far_meadow" (the airstrip strip, 240 x 30 m),
## "parcels". Today's map has only "yard". Callers may assume: an empty Rect2 for an unknown zone.
static func zone(id: String) -> Rect2:
	if MapPlan.on():
		return MapPlan.ranch_zone(id)
	return AREA if id == "yard" else Rect2()


## Will: give the zones named on the map, as rows [id, name, Rect2] (empty list on today's map but the yard).
static func zones() -> Array:
	var out: Array = []
	for id: String in ZONE_NAMES:
		var r := zone(id)
		if r.has_area():
			out.append([id, String(ZONE_NAMES[id]), r])
	return out


## Will: give the flat meadows the players may lay out freely (design 7.1: four of 40 x 40 m or more), rows
## [id, name, Rect2]. Empty on today's map.
static func meadows() -> Array:
	var out: Array = []
	for row: Array in zones():
		if ["barn_meadow", "hill_top", "west_meadow", "creek_pasture", "far_meadow"].has(String(row[0])):
			out.append(row)
	return out


## Will: give one named ranch spot of design 7.1 (gate, mailbox, cabin_door ... far_meadow, parking) on the
## ground: from the plan on the new map, from today's ranch otherwise. Callers may assume: Vector3.ZERO unknown.
static func spot(id: String) -> Vector3:
	if MapPlan.on():
		return MapPlan.spot(id) if (MapPlan.ranch().get("spots", {}) as Dictionary).has(id) else Vector3.ZERO
	return today_spots().get(id, Vector3.ZERO)


## Will: give today's ranch spots of design 7.1 as {id: Vector3} (Spots and the plan generator use the same
## numbers; on the new map the plan holds them, see spot()). far_meadow does not exist on today's map.
static func today_spots() -> Dictionary:
	var t := {}
	var coop: Rect2 = PENS["chicken"]
	var cc := coop.get_center()
	t["gate"] = GATE
	t["mailbox"] = GATE + Vector3(-2.0, 0.0, 6.0)
	t["cabin_door"] = HOUSE + Vector3(5.0, 0.0, 0.0)
	t["cabin_bed"] = BED
	t["cabin_stove"] = HOUSE
	t["cabin_shelf"] = HOUSE + Vector3(0.0, 0.0, -2.0)
	t["toolbox"] = HOUSE + Vector3(0.0, 0.0, 2.0)
	t["roof_hole_1"] = HOUSE + Vector3(-2.0, 0.0, 0.0)
	t["roof_hole_2"] = HOUSE + Vector3(2.0, 0.0, 0.0)
	t["porch_chair"] = BED + Vector3(0.0, 0.0, 2.0)
	t["well"] = WELL
	t["shed"] = SHED
	t["saw_bench"] = SHED + Vector3(-4.0, 0.0, 0.0)
	t["woodpile"] = WOODPILE
	t["barn_site"] = BARN
	t["barn_stall_3"] = BARN
	t["coop_site"] = Vector3(cc.x, 0.0, cc.y)
	t["coop_gap_1"] = Vector3(coop.position.x, 0.0, cc.y)
	t["coop_gap_2"] = Vector3(cc.x, 0.0, coop.position.y)
	t["coop_gap_3"] = Vector3(coop.end.x, 0.0, cc.y)
	t["field_block_1"] = FIELD_ORIGIN + Vector3(8.0, 0.0, 8.0)
	t["woodlot"] = BACK_GATE
	t["parking"] = STORAGE
	return t


## Rule checks of the ranch on the new map (empty = pass): the plan's spots in the home yard are today's spots
## (so every constant above is true on both maps), the meadows are big and flat enough, the plot is big enough.
static func plan_selftest() -> Array:
	var f: Array = []
	var was := MapPlan.on()
	MapPlan.force(true)
	var today := today_spots()
	for id: String in today:
		if id == "woodlot":
			continue   # the new plot has a real woodlot (a zone); today's is the back gate
		var p := spot(id)
		var q: Vector3 = today[id]
		if Vector2(p.x - q.x, p.z - q.z).length() > 0.5 or absf(p.y) > 0.15:
			f.append("ranch on the new map: spot '%s' is at %s, today's ranch has it at %s" % [id, str(p), str(q)])
	for id: String in ["far_meadow", "woodlot"]:
		if not on_land(spot(id).x, spot(id).z):
			f.append("ranch on the new map: spot '%s' is off the plot" % id)
	var big := 0
	for row: Array in meadows():
		var r: Rect2 = row[2]
		if r.size.x >= 40.0 and r.size.y >= 30.0:
			big += 1
		if String(row[0]) == "hill_top":
			r = Rect2(r.get_center() - Vector2(20.0, 20.0), Vector2(40.0, 40.0))   # a hill: its level summit is the meadow
		var lo := INF
		var hi := -INF
		for i in 5:
			for j in 5:
				var h := MapPlan.height(r.position.x + r.size.x * (0.1 + 0.2 * i), r.position.y + r.size.y * (0.1 + 0.2 * j))
				lo = minf(lo, h)
				hi = maxf(hi, h)
		if hi - lo > 4.0:
			f.append("ranch on the new map: meadow '%s' is not gentle (%.1f m from low to high)" % [String(row[1]), hi - lo])
	if big < 4:
		f.append("ranch on the new map: only %d meadows of 40 x 30 m or more (design 7.1 asks four)" % big)
	var far := zone("far_meadow")
	if far.size.x < 240.0 or far.size.y < 30.0:
		f.append("ranch on the new map: Far Meadow is %s, the airstrip needs 240 x 30 m" % str(far.size))
	if not land().encloses(AREA):
		f.append("ranch on the new map: today's ranch clearing is not inside the plot")
	MapPlan.force(was)
	return f
# --- end map seat ---
