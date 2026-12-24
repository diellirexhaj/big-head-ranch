class_name LandPlan
extends RefCounted
## Land seat: WHERE the wild land is and what stands on it. Pure numbers, the same on every PC (fixed seeds,
## no chance at run time): the parcels round the ranch, every tree, rock and bush in them, the trees of the
## static forest wall that stay standing, and the ranch outline for any set of claimed parcels.
##
## The ranch (RanchSpots.AREA, x -268..-168, z -58..58) is ringed by its tree belt. Around it lie, from the
## fence outwards: the neighbours' fields north (z < -76) and south (z > 74), the dirt road east (x -150),
## Bonk & Bramble Outfitters and the shooting range south-west (x -291..-259, z 62..125, kept free with 3 m to
## spare, and the way between them), Bear Woods west of x -280 with the bear's den and its warning sign, and
## Evergreen Acres tree farm beyond. So the wild land is:
##   n1..n3  a 14 m strip along the north fence      s1..s3  the same along the south fence (s1 stops short
##   w1..w3  a 12 m strip along the west fence,       of the outfitters)
##           up to the edge of Bear Woods (w2 holds the woodland trail and the back gate)
## The east side (the road and the entrance) is never touched.

const SEED := 7310
## [id, name on the sign / map, rect]
const PARCELS := [
	["n1", "Owl Thicket", Rect2(-280, -72, 46, 14)],
	["n2", "Birch Row", Rect2(-234, -72, 33, 14)],
	["n3", "Fox Corner", Rect2(-201, -72, 33, 14)],
	["s1", "Hollow Pines", Rect2(-260, 58, 26, 14)],
	["s2", "Bramble Edge", Rect2(-234, 58, 33, 14)],
	["s3", "Robin's Wood", Rect2(-201, 58, 33, 14)],
	["w1", "Mossy Knoll", Rect2(-280, -58, 12, 29)],
	["w2", "Trailhead Woods", Rect2(-280, -29, 12, 35)],
	["w3", "Elk Stand", Rect2(-280, 6, 12, 52)],
]
## Places of the other seats nothing of ours may stand on (grown by 3 m): Bonk & Bramble Outfitters with
## its yard, the shooting range south of it and the way between the two, the bear's den, the bear sign.
const KEEP_OUT := [Rect2(-291, 62, 32, 63)]
const KEEP_OUT_SPOTS := [[Vector2(-282, -10), 7.0], [Vector2(-276, 6), 2.8]]
const MAX_ITEMS := 99          # items per parcel (uid = parcel * 100 + item)
const TREE_GAP := 3.1          # trees stand at least this far apart
const TREE_DENSITY := 24.0     # about one tree per this many square metres
const TRAIL_CLEAR := 3.8       # the woodland trail stays open this wide (each side)

## Tree kinds, the same models as the belt (RanchV2.KINDS): [model, base scale].
const PINE := "res://assets/models/cartoon/polypizza-ccby/pine_tree_snow_chrislee.glb"
const TT := "res://assets/models/cartoon/tinytreats-homely-house/"
const CF := "res://assets/models/cartoon/kaykit-forest-nature/"
const KINDS := [[PINE, 2.0], [PINE, 2.6], [PINE, 2.3], [TT + "tree_large.glb", 2.0], [CF + "Tree_Bare_2_B_Color1.glb", 1.35]]
## One rock model and one bush model (each kind of model is one more draw call for the whole wild land).
const ROCKS := [[CF + "Rock_1_E_Color1.glb", 0.95], [CF + "Rock_1_E_Color1.glb", 1.1]]   # knee to hip high
const BUSHES := [[CF + "Bush_1_C_Color1.glb", 1.1], [CF + "Bush_1_C_Color1.glb", 0.9], [CF + "Bush_1_C_Color1.glb", 1.25]]

static var _items: Array = []        # parcel -> Array of item dictionaries
static var _bushes: Array = []       # parcel -> Array of [pos, kind, scale, yaw]
static var _wall: Array = []         # extra standing trees beyond the parcels: [pos, scale, kind]
static var _done := false


static func count() -> int:
	return PARCELS.size()


static func rect(i: int) -> Rect2:
	return PARCELS[i][2]


static func pid(i: int) -> String:
	return PARCELS[i][0]


static func title(i: int) -> String:
	return PARCELS[i][1]


## Parcel index of a point (or -1).
static func parcel_at(x: float, z: float) -> int:
	var p := Vector2(x, z)
	for i in PARCELS.size():
		if (PARCELS[i][2] as Rect2).has_point(p):
			return i
	return -1


## Items of parcel i: Array of {uid, kind ("tree"/"rock"), pos (Vector2), ...}. Built once, same on every PC.
static func items(i: int) -> Array:
	_ensure()
	return _items[i] if i >= 0 and i < _items.size() else []


static func item(uid: int) -> Dictionary:
	var pi := uid / 100
	var ii := uid % 100
	if uid < 0 or pi >= PARCELS.size():
		return {}
	var arr := items(pi)
	return arr[ii] if ii < arr.size() else {}


static func bushes(i: int) -> Array:
	_ensure()
	return _bushes[i] if i >= 0 and i < _bushes.size() else []


## Trees of the forest wall outside the parcels (they never fall): the ranch stays "confined by trees".
static func wall_trees() -> Array:
	_ensure()
	return _wall


## True when a belt tree at p belongs to a parcel (the belt leaves it out; the land seat draws it).
static func in_any(p: Vector2, grow: float = 0.0) -> bool:
	for pc: Array in PARCELS:
		if (pc[2] as Rect2).grow(grow).has_point(p):
			return true
	return false


static func _trail_dist(p: Vector2) -> float:
	var d := 9999.0
	for k in RanchSpots.TRAIL.size() - 1:
		d = minf(d, RanchSpots._seg_dist(p, RanchSpots.TRAIL[k], RanchSpots.TRAIL[k + 1]))
	return d


## Tree sizes in the wild land (a younger wood than the old giants of the belt behind it, so an axe makes
## sense and the camera fits under the branches): [scale from, scale to, blows, wood].
const SIZES := [[0.85, 1.0, 3, 2], [1.15, 1.35, 5, 3], [1.5, 1.75, 7, 4]]
const BIRCH_SCALE := 0.75      # the bare birch model is taller and thinner


## Which way the trees of a parcel lean (and fall): towards the ranch land in front of them, where it is open.
static func lean_dir(i: int) -> Vector2:
	var rc: Rect2 = PARCELS[i][2]
	var a := RanchSpots.AREA
	if rc.end.y <= a.position.y + 0.1:
		return Vector2(0, 1)       # north strip: towards the ranch (south)
	if rc.position.y >= a.end.y - 0.1:
		return Vector2(0, -1)      # south strip
	return Vector2(1, 0)           # west strips: east, towards the ranch


static func _ensure() -> void:
	if _done:
		return
	_done = true
	_items = []
	_bushes = []
	_wall = []
	var belt: Array = RanchSpots.belt_trees() if RanchSpots.V2 else []
	for i in PARCELS.size():
		var rc: Rect2 = PARCELS[i][2]
		var rng := RandomNumberGenerator.new()
		rng.seed = SEED + i * 977
		var trees: Array = []
		# 1) the belt trees that already stand here (so the forest looks the same before anyone chops)
		for t: Array in belt:
			var p: Vector2 = t[0]
			if rc.grow(-0.6).has_point(p) and _trail_dist(p) > TRAIL_CLEAR and _far_from(trees, p, TREE_GAP * 0.8) and not kept_out(p, 1.0):
				var bk := int(t[2])
				trees.append([p, 4 if bk == 4 else 0, 0 if float(t[1]) < 0.9 else (1 if float(t[1]) < 1.15 else 2)])   # the wild wood: pines and a few birches
		# 2) fill up to forest density with fixed-seed trees
		var want := int(rc.get_area() / TREE_DENSITY)
		var tries := 0
		while trees.size() < want and tries < 900:
			tries += 1
			var p := Vector2(rng.randf_range(rc.position.x + 1.2, rc.end.x - 1.2), rng.randf_range(rc.position.y + 1.2, rc.end.y - 1.2))
			if _trail_dist(p) < TRAIL_CLEAR or not _far_from(trees, p, TREE_GAP) or kept_out(p, 1.0):
				continue
			var kind := rng.randi_range(0, 2)
			if rng.randf() < 0.12:
				kind = 4
			trees.append([p, kind, rng.randi_range(0, 2)])
		var out: Array = []
		var toward := lean_dir(i)
		for t: Array in trees:
			if out.size() >= MAX_ITEMS - 8:
				break
			var p: Vector2 = t[0]
			var kind: int = t[1]
			var sz: Array = SIZES[int(t[2])]
			var sc: float = rng.randf_range(float(sz[0]), float(sz[1])) * (BIRCH_SCALE if kind == 4 else 1.0)
			var lean := toward.rotated(rng.randf_range(-0.6, 0.6))
			out.append({"uid": i * 100 + out.size(), "kind": "tree", "pos": p, "tk": kind, "sc": sc, "yaw": rng.randf() * TAU,
				"lean": lean, "hp": int(sz[2]), "wood": int(sz[3]) + (1 if sc > 1.68 else 0), "cls": int(t[2])})
		# 3) a few rocks in the gaps
		var nrocks := clampi(int(rc.get_area() / 260.0), 2, 4)
		tries = 0
		var rocks := 0
		while rocks < nrocks and tries < 400:
			tries += 1
			var p := Vector2(rng.randf_range(rc.position.x + 1.5, rc.end.x - 1.5), rng.randf_range(rc.position.y + 1.5, rc.end.y - 1.5))
			if _trail_dist(p) < TRAIL_CLEAR + 0.5 or not _far_from(trees, p, 2.6) or kept_out(p, 1.5):
				continue
			var ok := true
			for it: Dictionary in out:
				if it.kind == "rock" and (it.pos as Vector2).distance_to(p) < 5.0:
					ok = false
			if not ok:
				continue
			var big := rng.randf() < 0.4
			out.append({"uid": i * 100 + out.size(), "kind": "rock", "pos": p, "rk": rng.randi_range(0, 1), "sc": (1.25 if big else 1.0) * rng.randf_range(0.9, 1.1),
				"yaw": rng.randf() * TAU, "hp": 4 if big else 3, "stone": 3 if big else 2})
			rocks += 1
		_items.append(out)
		# 4) bushes (cleared with the land when it is claimed)
		var bl: Array = []
		tries = 0
		while bl.size() < int(rc.get_area() / 90.0) and tries < 300:
			tries += 1
			var p := Vector2(rng.randf_range(rc.position.x + 0.8, rc.end.x - 0.8), rng.randf_range(rc.position.y + 0.8, rc.end.y - 0.8))
			if _trail_dist(p) < TRAIL_CLEAR or kept_out(p, 0.8):
				continue
			var near := false
			for it: Dictionary in out:
				if (it.pos as Vector2).distance_to(p) < 1.6:
					near = true
			if not near:
				bl.append([p, rng.randi_range(0, BUSHES.size() - 1), rng.randf_range(0.8, 1.2), rng.randf() * TAU])
		_bushes.append(bl)
	# 5) the outer wall: one or two rows of trees just outside the outer edge of every parcel, where the
	#    belt or the deep forest leave a gap (never on the neighbours' fields, the road or the tree farm)
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = SEED + 31
	var standing: Array = []
	for t: Array in belt:
		if not in_any(t[0] as Vector2):
			standing.append(t[0])
	for i in PARCELS.size():
		var rc: Rect2 = PARCELS[i][2]
		var edges := _outer_edges(rc)
		for e: Array in edges:
			var a: Vector2 = e[0]
			var b: Vector2 = e[1]
			var outv: Vector2 = e[2]
			var n := int(a.distance_to(b) / 3.4)
			for k in n:
				for row in 2:
					var p := a.lerp(b, (float(k) + 0.5 + (0.5 if row == 1 else 0.0)) / float(n)) + outv * (1.8 + row * 3.0 + rng2.randf_range(-0.5, 0.5))
					if not _wall_ok(p) or not _far_from_pts(standing, p, 2.6):
						continue
					standing.append(p)
					var kind := rng2.randi_range(0, 2)
					_wall.append([p, [0.8, 1.0, 1.3][rng2.randi_range(0, 2)] * rng2.randf_range(0.92, 1.08), kind])


## Edges of a parcel that face away from the ranch (and from every other parcel): [a, b, outward].
static func _outer_edges(rc: Rect2) -> Array:
	var out: Array = []
	var sides := [
		[Vector2(rc.position.x, rc.position.y), Vector2(rc.end.x, rc.position.y), Vector2(0, -1)],
		[Vector2(rc.position.x, rc.end.y), Vector2(rc.end.x, rc.end.y), Vector2(0, 1)],
		[Vector2(rc.position.x, rc.position.y), Vector2(rc.position.x, rc.end.y), Vector2(-1, 0)],
		[Vector2(rc.end.x, rc.position.y), Vector2(rc.end.x, rc.end.y), Vector2(1, 0)],
	]
	for s: Array in sides:
		var mid: Vector2 = ((s[0] as Vector2) + (s[1] as Vector2)) * 0.5 + (s[2] as Vector2) * 1.0
		if RanchSpots.AREA.has_point(mid) or in_any(mid):
			continue
		out.append(s)
	return out


## May a wall tree stand here? Not on the neighbours' fields, the road, the entrance, the tree farm or the trail.
## Not on a place of another seat (see KEEP_OUT).
static func kept_out(p: Vector2, r: float = 0.0) -> bool:
	for rc: Rect2 in KEEP_OUT:
		if rc.grow(r).has_point(p):
			return true
	for sp: Array in KEEP_OUT_SPOTS:
		if (sp[0] as Vector2).distance_to(p) < float(sp[1]) + r:
			return true
	return false


static func _wall_ok(p: Vector2) -> bool:
	if absf(p.y) > 75.5 or p.x > -158.0 or p.x < -280.5:   # west of the wild land: Bear Woods is forest already
		return false
	if kept_out(p, 1.0):
		return false
	if p.x > RanchSpots.AREA.end.x - 26.0 and absf(p.y) < RanchSpots.ENTRANCE_HALF + 5.0:
		return false
	if _trail_dist(p) < TRAIL_CLEAR:
		return false
	return not RanchSpots.AREA.grow(1.0).has_point(p) and not in_any(p, 0.8)


static func _far_from(trees: Array, p: Vector2, d: float) -> bool:
	for t: Array in trees:
		if (t[0] as Vector2).distance_to(p) < d:
			return false
	return true


static func _far_from_pts(pts: Array, p: Vector2, d: float) -> bool:
	for q: Vector2 in pts:
		if q.distance_to(p) < d:
			return false
	return true


# ------------------------------------------------------------------ the ranch outline
## The ranch land for a set of claimed parcels: AREA plus their rects.
static func land_rects(claimed: Array) -> Array:
	var out: Array = [RanchSpots.AREA]
	for i in PARCELS.size():
		if i < claimed.size() and bool(claimed[i]):
			out.append(PARCELS[i][2])
	return out


static func in_rects(rects: Array, p: Vector2) -> bool:
	for r: Rect2 in rects:
		if r.has_point(p):
			return true
	return false


## Parcel i touches ranch land along an edge (it can be worked and claimed).
static func touches(i: int, claimed: Array) -> bool:
	var rc: Rect2 = PARCELS[i][2]
	var land := land_rects(claimed)
	# sample just outside each edge
	var steps := 12
	for k in steps:
		var t := (float(k) + 0.5) / float(steps)
		for q: Vector2 in [Vector2(lerpf(rc.position.x, rc.end.x, t), rc.position.y - 0.5), Vector2(lerpf(rc.position.x, rc.end.x, t), rc.end.y + 0.5),
				Vector2(rc.position.x - 0.5, lerpf(rc.position.y, rc.end.y, t)), Vector2(rc.end.x + 0.5, lerpf(rc.position.y, rc.end.y, t))]:
			if in_rects(land, q):
				return true
	return false


## The fence line round the ranch land: Array of [a, b] (Vector2) straight runs, merged and in 0.5 m steps.
static func outline(claimed: Array) -> Array:
	var land := land_rects(claimed)
	var segs: Array = []
	for r: Rect2 in land:
		var sides := [
			[Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y), Vector2(0, -0.25)],
			[Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.end.y), Vector2(0, 0.25)],
			[Vector2(r.position.x, r.position.y), Vector2(r.position.x, r.end.y), Vector2(-0.25, 0)],
			[Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y), Vector2(0.25, 0)],
		]
		for s: Array in sides:
			var a: Vector2 = s[0]
			var b: Vector2 = s[1]
			var o: Vector2 = s[2]
			var n := maxi(1, int(round(a.distance_to(b) / 0.5)))
			var run_start := -1
			for k in n + 1:
				var inside := true
				if k < n:
					var m := a.lerp(b, (float(k) + 0.5) / float(n))
					inside = in_rects(land, m + o) or not in_rects(land, m - o)
				if not inside and run_start < 0:
					run_start = k
				elif inside and run_start >= 0:
					segs.append([a.lerp(b, float(run_start) / float(n)), a.lerp(b, float(k) / float(n))])
					run_start = -1
	return segs
