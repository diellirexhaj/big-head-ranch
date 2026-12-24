extends RefCounted
## Map package B - the GROUND of Evergreen Valley (docs/full/MAP_PLAN.md 2.7, 2.10, 3).
## The land is drawn and made solid in tiles of 200 m, straight from MapPlan.height():
##  - every tile always has a FAR mesh (10 m cells, 2.5 m along a shore): cheap, no collision, what you see
##    from a hill or from a plane. Near a road it is pushed 35 cm under the road so a far road is never hidden;
##  - a tile within 230 m of the camera gets its MID mesh (4 m cells, 1 m along a shore; 6 cm under roads);
##  - a tile right round the camera, a player or a vehicle gets its EXACT mesh (4 m cells, cut to 1 m along
##    every road edge, building and shore) with collision. Mid and exact meshes are worked out on worker
##    threads and swapped in; they are freed again when everybody has left.
## Why nothing can poke through a road or hover under a house, by construction:
##  the plan keeps the ground level for 2.0 m beyond every road corridor and 1.5 m beyond every building box.
##  A 4 m cell that touches a corridor (or a box) AND ground beyond that level margin is cut into 16 cells of
##  1 m, whose triangles are 1.41 m long at most - shorter than either margin. So no triangle of the ground can
##  have one corner inside a corridor or a box and another on ground that is not level with it: inside every
##  corridor and under every building the mesh IS the plan's height, not an approximation between samples.
##  Level grounds (runway, plaza ...) have whole-metre edges, which are cell edges of the 1 m cells. River banks
##  and the lake shore are cut into 1 m cells as well, so the bank curve and the bridge cuts are smooth.
##  Every vertex is MapPlan.height() at its place; collision uses the very same triangles.
## Heights are worked out by Eval below: the same arithmetic as MapPlan.height() line for line, on MapPlan's
## own lists, but with its scratch values in the object, so each worker thread has its own (MapPlan keeps its
## scratch in static variables: one thread only), and it also hands out what the mesh needs to know about a
## point (distance to the corridor, to the nearest building box, to the water). build() compares the two at
## 400 points and falls back to MapPlan.height() itself, on one thread, if they ever differ.
## Other builders: put a node into the group "ground_focus" if it needs solid ground under it while no player or
## vehicle is near (players, vehicles and the camera are followed already).
## No class_name (parts are loaded by path, see plan_world.gd). Use from another part:
##   const Ground := preload("res://scripts/mapplan/plan_ground.gd");  var ev := Ground.Eval.new(Ground.shared())

const TILE := 200.0
const NEAR_CELL := 4.0
const MID_CELL := 8.0         # mid meshes (70 to 230 m away): coarser, nothing needs them exact
const FAR_CELL := 20.0        # far meshes (beyond): coarser still
const FAR_SINK := 0.35       # far meshes lie this far under a road (never over it)
const SUB := 4                # a cut cell becomes SUB x SUB cells
const KERB := 1.42            # a fine triangle's longest side: points this near a corridor keep the road height (see _pt)
const BENT_TOL := 0.01        # a 4 m cell on the road is cut fine where the road's height bends more than this in it
const MID_SINK := 0.06        # mid meshes lie this far under a road
const NEAR_R := 230.0         # tiles this near the camera get their mid mesh
const KEEP_R := 300.0         # ... and keep it until the camera is this far away
const EXACT_VIEW := 50.0      # tiles this near the camera get their exact mesh
const SOLID_R := 70.0         # tiles this near a player are exact and solid
const PARKED_R := 12.0        # ... and this near a vehicle or a "ground_focus" node that stands still
const LEAD_S := 2.5           # ... plus this many seconds of their speed ahead (fast cars, planes), at most LEAD_MAX
const LEAD_MAX := 220.0
const EXACT_KEEP := 55.0      # an exact tile stays until everybody is this much further away than it took to get it
const MAX_JOBS := 3           # tiles worked out at the same time (worker threads)
const WBAND := 3.2            # the bank curve reaches 3 m to each side of the water's edge
const SKIRT := [1.2, 4.0, 10.0]  # a strip hanging down from every tile edge hides the seams (exact, mid, far)
const SNOW_A := Color("#dde5ef")
const SNOW_B := Color("#c3cfdf")
const GRASS := Color("#9fb18d")
const ROCK_A := Color("#8b857e")
const ROCK_B := Color("#67615d")
const EARTH := Color("#76695f")
const MUD := Color("#c9bfae")
const SNOW_SHADE := Color("#a7b6d3")
const SNOW_LIT := Color("#f6f2ea")
const PAINT_LIGHT := Vector3(-0.42, 0.72, 0.55)

static var _shared: Dictionary = {}
static var _streamer_id := 0


# ============================================================================================ entry
## Will: build the ground of the new map under root (one node "PlanGround"). Same on every PC.
static func build(root: Node3D) -> void:
	var t0 := Time.get_ticks_msec()
	var part := MapPlan.part_root(root, "PlanGround")
	var s := shared()
	var diff := check_heights(400)
	var st := Streamer.new()
	st.name = "Tiles"
	if diff > 0.0005:
		s["exact"] = false
		st.check_line = "DIFFERENT from MapPlan.height (worst %.4f m): using MapPlan.height itself, slowly" % diff
		push_warning("[ground] " + st.check_line)
	else:
		st.check_line = "same as MapPlan.height at 400 points (worst difference %.7f m)" % diff
	part.add_child(st)
	_streamer_id = st.get_instance_id()
	st.start(s)
	print("[ground] %d tiles of %d m, far meshes %d triangles in %d ms; exact tiles ready round the start: %d (%d triangles) in %d ms; height check: %s" % [
		st.far_nodes.size(), int(TILE), st.far_tris, st.far_ms, st.near_nodes.size(), st.near_tris(), Time.get_ticks_msec() - t0 - st.far_ms, st.check_line])


## Will: give the tile streamer (null before build()).
static func streamer() -> Streamer:
	return instance_from_id(_streamer_id) as Streamer if _streamer_id != 0 else null


## Will: make the ground round a point complete NOW (mid meshes within `radius`, exact meshes with collision
## within `exact_radius`): after a teleport, for a picture tour. Blocks for as long as the tiles take.
static func settle(at: Vector3, radius: float = NEAR_R, exact_radius: float = EXACT_VIEW) -> void:
	var st := streamer()
	if st != null and is_instance_valid(st):
		st.settle(at, radius, exact_radius)


## Will: give everything Eval needs, prepared once on the main thread (read-only afterwards, so worker threads
## may share it).
static func shared() -> Dictionary:
	if not _shared.is_empty():
		return _shared
	var d: Dictionary = MapPlan.data()
	var s := {}
	s["sx0"] = MapPlan._sx0
	s["sz0"] = MapPlan._sz0
	s["sx1"] = MapPlan._sx1
	s["sz1"] = MapPlan._sz1
	s["sy0"] = MapPlan._sy0
	s["sy1"] = MapPlan._sy1
	s["scor"] = MapPlan._scor
	s["shw"] = MapPlan._shw
	s["grid"] = MapPlan._grid
	s["lot_grid"] = MapPlan._lot_grid
	s["hills"] = MapPlan._hills
	s["flats"] = MapPlan._flats
	s["bounds"] = MapPlan._bounds
	s["rim"] = MapPlan._rim
	s["rim_push"] = MapPlan._rim_push
	s["bx"] = MapPlan._bx
	s["bz"] = MapPlan._bz
	s["bfx"] = MapPlan._bfx
	s["bfz"] = MapPlan._bfz
	s["bhw"] = MapPlan._bhw
	s["bhd"] = MapPlan._bhd
	s["by"] = MapPlan._by
	s["blevel"] = MapPlan._blevel
	s["wx0"] = MapPlan._wx0
	s["wz0"] = MapPlan._wz0
	s["wx1"] = MapPlan._wx1
	s["wz1"] = MapPlan._wz1
	s["wy0"] = MapPlan._wy0
	s["wy1"] = MapPlan._wy1
	s["whalf"] = MapPlan._whalf
	s["wgrid"] = MapPlan._wgrid
	s["lake"] = MapPlan._lake
	s["exits"] = river_exits()
	s["ox"] = MapPlan._ox
	s["oz"] = MapPlan._oz
	s["datum"] = MapPlan._datum
	s["home"] = MapPlan._home
	# the lots' rectangles as flat lists (doubles: the same numbers MapPlan._lot_dist reads from the JSON)
	var l_fx := PackedFloat64Array()
	var l_fz := PackedFloat64Array()
	var l_cx := PackedFloat64Array()
	var l_cz := PackedFloat64Array()
	var l_w2 := PackedFloat64Array()
	var l_d2 := PackedFloat64Array()
	for l: Dictionary in MapPlan._lots:
		l_fx.append(float(l["face"][0]))
		l_fz.append(float(l["face"][1]))
		l_cx.append(float(l["x"]))
		l_cz.append(float(l["z"]))
		l_w2.append(float(l["w"]) * 0.5)
		l_d2.append(float(l["d"]) * 0.5)
	s["l_fx"] = l_fx
	s["l_fz"] = l_fz
	s["l_cx"] = l_cx
	s["l_cz"] = l_cz
	s["l_w2"] = l_w2
	s["l_d2"] = l_d2
	var res: Array = []
	for rs: Array in d.get("reserved", []):
		res.append(Rect2(float(rs[1]), float(rs[2]), float(rs[3]), float(rs[4])))
	s["reserved"] = res
	var yard: Rect2 = MapPlan.ranch_zone("yard")
	s["yard"] = yard
	s["exact"] = true
	_shared = s
	return _shared


## Will: give the rivers that leave the region: [outer end, 900 m further out, half width, ice height] each (the
## river ribbon and the valley beyond the edge follow them).
static func river_exits() -> Array:
	var b: Rect2 = MapPlan.bounds()
	var out: Array = []
	for rv: Dictionary in (MapPlan.data().get("water", {}) as Dictionary).get("rivers", []):
		var pts: Array = rv["pts"]
		if pts.size() < 2:
			continue
		for end in 2:
			var i0 := 0 if end == 0 else pts.size() - 1
			var i1 := 1 if end == 0 else pts.size() - 2
			var p := Vector2(float(pts[i0][0]), float(pts[i0][1]))
			var q := Vector2(float(pts[i1][0]), float(pts[i1][1]))
			var edge_d := minf(minf(p.x - b.position.x, b.end.x - p.x), minf(p.y - b.position.y, b.end.y - p.y))
			if edge_d > 1.0:
				continue
			var dir := (p - q).normalized()
			out.append([p, p + dir * 900.0, float(rv["w"]) * 0.5, float(pts[i0][2]) if (pts[i0] as Array).size() > 2 else 0.0])
	return out


## Will: compare Eval.h() with MapPlan.height() at `count` fixed points all over the region and at road edges.
## Returns the largest difference in metres (0.0 = the same arithmetic).
static func check_heights(count: int = 400) -> float:
	var ev := Eval.new(shared())
	var b: Rect2 = MapPlan.bounds()
	var worst := 0.0
	for i in count:
		var fx := fposmod(float(i) * 0.61803398875, 1.0)
		var fz := fposmod(float(i) * 0.75487766625, 1.0)
		var x := b.position.x + fx * b.size.x
		var z := b.position.y + fz * b.size.y
		if i % 4 == 1:
			# on purpose near roads, lots and water: the edges of this point's nearest road
			var e: Dictionary = MapPlan.edge(i % MapPlan.edges().size())
			var pts: Array = e.get("pts", [])
			if pts.size() > 1:
				var q: Array = pts[i % pts.size()]
				x = float(q[0]) + (fx - 0.5) * 60.0
				z = float(q[1]) + (fz - 0.5) * 60.0
		elif i % 4 == 2:
			var water: Dictionary = MapPlan.data().get("water", {})
			var rivers: Array = water.get("rivers", [])
			if not rivers.is_empty():
				var rp: Array = (rivers[i % rivers.size()] as Dictionary)["pts"]
				var q2: Array = rp[(i * 7) % rp.size()]
				x = float(q2[0]) + (fx - 0.5) * 70.0
				z = float(q2[1]) + (fz - 0.5) * 70.0
		if not b.has_point(Vector2(x, z)):
			continue   # beyond the region the land is the ground builder's own (Eval.beyond)
		worst = maxf(worst, absf(ev.h(x, z) - MapPlan.height(x, z)))
	return worst


# ============================================================================================ heights
## The plan's ground height with everything a mesh builder wants to know about the point, and the tile mesh
## itself. One per thread (it keeps scratch values); everything it reads is shared and never written.
class Eval extends RefCounted:
	var sx0: PackedFloat32Array
	var sz0: PackedFloat32Array
	var sx1: PackedFloat32Array
	var sz1: PackedFloat32Array
	var sy0: PackedFloat32Array
	var sy1: PackedFloat32Array
	var scor: PackedFloat32Array
	var shw: PackedFloat32Array
	var grid: Dictionary
	var lot_grid: Dictionary
	var hills: Array
	var flats: Array
	var bounds: Rect2
	var bpx := 0.0
	var bpz := 0.0
	var bex := 0.0
	var bez := 0.0
	var rim := 110.0
	var rim_push: Array = []
	var bx: PackedFloat32Array
	var bz: PackedFloat32Array
	var bfx: PackedFloat32Array
	var bfz: PackedFloat32Array
	var bhw: PackedFloat32Array
	var bhd: PackedFloat32Array
	var by: PackedFloat32Array
	var blevel: PackedByteArray
	var l_fx: PackedFloat64Array
	var l_fz: PackedFloat64Array
	var l_cx: PackedFloat64Array
	var l_cz: PackedFloat64Array
	var l_w2: PackedFloat64Array
	var l_d2: PackedFloat64Array
	var reserved: Array
	var wx0: PackedFloat32Array
	var wz0: PackedFloat32Array
	var wx1: PackedFloat32Array
	var wz1: PackedFloat32Array
	var wy0: PackedFloat32Array
	var wy1: PackedFloat32Array
	var whalf: PackedFloat32Array
	var wgrid: Dictionary
	var lake: PackedFloat32Array
	var exit_a: Array = []        # rivers leaving the map: outward segments [a, b] (Vector2), half width, ice height
	var exit_b: Array = []
	var exit_half := PackedFloat32Array()
	var exit_y := PackedFloat32Array()
	var ox := 0.0
	var oz := 0.0
	var datum := 0.0
	var home: PackedFloat32Array
	var yard: Rect2
	var exact := true
	var noise: FastNoiseLite
	# answers of the last h(): distance to the nearest road corridor's edge (1000 = none near), the road's
	# height there, distance to the nearest level building box (1000 = none), distance to the water's edge
	# (exact below 40 m, else some number above 40) and the height of that water
	var cor_d := 1000.0
	var road_y := 0.0
	var box_d := 1000.0
	var wd := 1000.0
	var wlevel := 0.0
	var q_i := -1
	var q_d := 0.0
	var q_t := 0.0
	var q_best := 0.0
	# the lattice of the tile being built
	var _w := 0
	var _lod := 0
	var _s := 1.0
	var _lx := 0.0
	var _lz := 0.0
	var _have: PackedByteArray
	var _hh: PackedFloat32Array
	var _cc: PackedFloat32Array
	var _bb: PackedFloat32Array
	var _ww: PackedFloat32Array
	var _vid: PackedInt32Array
	var _vk: PackedInt32Array
	var evals := 0
	var kerbed := 0                # lattice points held at the road's height beside a corridor (see _pt)

	func _init(s: Dictionary) -> void:
		sx0 = s["sx0"]
		sz0 = s["sz0"]
		sx1 = s["sx1"]
		sz1 = s["sz1"]
		sy0 = s["sy0"]
		sy1 = s["sy1"]
		scor = s["scor"]
		shw = s["shw"]
		grid = s["grid"]
		lot_grid = s["lot_grid"]
		hills = s["hills"]
		flats = s["flats"]
		bounds = s["bounds"]
		bpx = bounds.position.x
		bpz = bounds.position.y
		bex = bounds.end.x
		bez = bounds.end.y
		rim = s["rim"]
		rim_push = s.get("rim_push", [])
		bx = s["bx"]
		bz = s["bz"]
		bfx = s["bfx"]
		bfz = s["bfz"]
		bhw = s["bhw"]
		bhd = s["bhd"]
		by = s["by"]
		blevel = s["blevel"]
		l_fx = s["l_fx"]
		l_fz = s["l_fz"]
		l_cx = s["l_cx"]
		l_cz = s["l_cz"]
		l_w2 = s["l_w2"]
		l_d2 = s["l_d2"]
		reserved = s["reserved"]
		wx0 = s["wx0"]
		wz0 = s["wz0"]
		wx1 = s["wx1"]
		wz1 = s["wz1"]
		wy0 = s["wy0"]
		wy1 = s["wy1"]
		whalf = s["whalf"]
		wgrid = s["wgrid"]
		lake = s["lake"]
		ox = s["ox"]
		oz = s["oz"]
		for row: Array in s["exits"]:
			exit_a.append(row[0])
			exit_b.append(row[1])
			exit_half.append(float(row[2]))
			exit_y.append(float(row[3]))
		datum = s["datum"]
		home = s["home"]
		yard = s["yard"]
		exact = s["exact"]
		noise = FastNoiseLite.new()
		noise.seed = 1225
		noise.frequency = 0.008
		noise.fractal_octaves = 3

	## MapPlan.base_height(), the same arithmetic (hills too far away to change the sum are skipped).
	func base(x: float, z: float) -> float:
		var tx := x - ox
		var tz := z - oz
		var hh := 6.0 - datum + 2.2 * sin(tx * 0.0061 + 1.3) * cos(tz * 0.0053 - 0.4) + 1.4 * sin(tx * 0.013 - tz * 0.011)
		for hl: PackedFloat32Array in hills:
			var dx := x - hl[0]
			var dz := z - hl[1]
			var s := hl[2] * 0.5
			var e := (dx * dx + dz * dz) / (2.0 * s * s)
			if e < 46.0:
				hh += hl[3] * exp(-e)
		var rim_d := rim_dist(x, z)
		if rim_d < rim:
			# the natural rim (MapPlan.base_height, marked mapb block): the same arithmetic
			var wob := 35.0 + 22.0 * sin(x * 0.0113 + 1.7) * cos(z * 0.0097 - 0.6) + 13.0 * sin(x * 0.029 - z * 0.023 + 0.4)
			var rd := rim_d + wob * smoothstep(rim, rim - 25.0, rim_d)
			var t := 1.0 - clampf(rd / rim, 0.0, 1.0)
			var amp := 48.0 * (0.72 + 0.28 * sin(x * 0.0061 - z * 0.0047 + 2.1) + 0.12 * sin(x * 0.017 + z * 0.013))
			hh += amp * t * t * (3.0 - 2.0 * t)
			hh += 9.0 * sin(x * 0.021 + 0.3) * sin(z * 0.019 - 1.1) * (1.0 - smoothstep(55.0, rim - 5.0, rim_d)) * t
		if home.size() == 5:
			var hx := maxf(maxf(home[0] - x, x - home[2]), 0.0)
			var hz := maxf(maxf(home[1] - z, z - home[3]), 0.0)
			if hx < home[4] and hz < home[4]:
				hh *= smoothstep(0.0, home[4], sqrt(hx * hx + hz * hz))
		return hh

	## MapPlan.rim_dist(): the distance to the edge as the rim sees it (it starts beyond every pad + ramp near the edge).
	func rim_dist(x: float, z: float) -> float:
		return MapPlan._rim_dist(x, z, bounds, rim, rim_push)

	## MapPlan._water(), the same arithmetic: fills wd (distance to the water's edge, below 0 inside; exact up
	## to about 60 m) and wlevel (the ice height of that water).
	func water(x: float, z: float) -> void:
		var best := 1000.0
		wlevel = 0.0
		if lake.size() == 5:
			var lx := (x - lake[0]) / lake[2]
			var lz := (z - lake[1]) / lake[3]
			best = (sqrt(lx * lx + lz * lz) - 1.0) * minf(lake[2], lake[3])
			wlevel = lake[4]
		var key := Vector2i(floori(x / 40.0), floori(z / 40.0))
		if wgrid.has(key):
			var rows: Array = wgrid[key]
			for r: int in rows:
				var ax := wx0[r]
				var az := wz0[r]
				var dx := wx1[r] - ax
				var dz := wz1[r] - az
				var l2 := dx * dx + dz * dz
				var t := clampf(((x - ax) * dx + (z - az) * dz) / l2, 0.0, 1.0) if l2 > 0.000001 else 0.0
				var ex := x - (ax + dx * t)
				var ez := z - (az + dz * t)
				var d := sqrt(ex * ex + ez * ez) - whalf[r]
				if d < best:
					best = d
					wlevel = lerpf(wy0[r], wy1[r], t)
		wd = best

	## MapPlan._near(): the nearest road piece (by the distance to its corridor's edge): fills q_i, q_d, q_t.
	func near(x: float, z: float) -> bool:
		var key := Vector2i(floori(x / 40.0), floori(z / 40.0))
		if not grid.has(key):
			q_i = -1
			return false
		var best := INF
		var rows: Array = grid[key]
		for r: int in rows:
			var ax := sx0[r]
			var az := sz0[r]
			var dx := sx1[r] - ax
			var dz := sz1[r] - az
			var l2 := dx * dx + dz * dz
			var t := 0.0
			if l2 > 0.000001:
				t = clampf(((x - ax) * dx + (z - az) * dz) / l2, 0.0, 1.0)
			var ex := x - (ax + dx * t)
			var ez := z - (az + dz * t)
			var d := sqrt(ex * ex + ez * ez)
			if d - scor[r] < best:
				best = d - scor[r]
				q_i = r
				q_d = d
				q_t = t
		q_best = best
		return best < 56.0

	## MapPlan._road_y(), the same arithmetic (right after near() answered true): the pieces whose corridor edge is
	## within ROAD_BLEND of the nearest one's share the height (rounded distances), each on its own grade.
	func road(x: float, z: float) -> float:
		var rows: Array = grid[Vector2i(floori(x / 40.0), floori(z / 40.0))]
		var rr := MapPlan.ROAD_ROUND * MapPlan.ROAD_ROUND
		var best := INF
		for r: int in rows:
			var bx0 := sx0[r]
			var bz0 := sz0[r]
			var ddx := sx1[r] - bx0
			var ddz := sz1[r] - bz0
			var ll := ddx * ddx + ddz * ddz
			var tt := 0.0
			if ll > 0.000001:
				tt = clampf(((x - bx0) * ddx + (z - bz0) * ddz) / ll, 0.0, 1.0)
			var fx := x - (bx0 + ddx * tt)
			var fz := z - (bz0 + ddz * tt)
			best = minf(best, sqrt(fx * fx + fz * fz + rr) - scor[r])
		var lim := best + MapPlan.ROAD_BLEND
		var sw := 0.0
		var sy := 0.0
		for r: int in rows:
			var ax := sx0[r]
			var az := sz0[r]
			var dx := sx1[r] - ax
			var dz := sz1[r] - az
			var l2 := dx * dx + dz * dz
			var tu := 0.0
			if l2 > 0.000001:
				tu = ((x - ax) * dx + (z - az) * dz) / l2
			var t := clampf(tu, 0.0, 1.0)
			var ex := x - (ax + dx * t)
			var ez := z - (az + dz * t)
			var rel := sqrt(ex * ex + ez * ez + rr) - scor[r]
			if rel >= lim:
				continue
			var w := lim - rel
			w *= w
			if l2 > 0.000001:
				var e := MapPlan.ROAD_EXTRA / sqrt(l2)
				tu = clampf(tu, -e, 1.0 + e)
			sy += w * lerpf(sy0[r], sy1[r], tu)
			sw += w
		return sy / sw if sw > 0.0 else lerpf(sy0[q_i], sy1[q_i], q_t)

	## MapPlan._pads(), the same arithmetic; also fills box_d (distance to the nearest level building box, 1000 =
	## none within 8 m), also inside a road corridor where the pads do not apply.
	func pads(h0: float, x: float, z: float, cd: float) -> float:
		box_d = 1000.0
		var key := Vector2i(floori(x / 40.0), floori(z / 40.0))
		if not lot_grid.has(key):
			return h0
		var rows: Array = lot_grid[key]
		var bmin := 8.0
		for li: int in rows:
			if blevel[li] != 0:
				bmin = minf(bmin, bdist(li, x, z))
		if bmin >= 8.0:
			return h0
		box_d = bmin
		if cd <= 0.0:
			return h0
		var lim := bmin + MapPlan.PAD_FLAT
		var road_w := smoothstep(MapPlan.PAD_ROAD + 4.0, MapPlan.PAD_ROAD + 8.0, cd)
		var e_out := maxf(cd - MapPlan.PAD_ROAD, 0.0)
		var sw := 0.0
		var sp := 0.0
		var sc := 0.0
		for li: int in rows:
			if blevel[li] == 0:
				continue
			var bd := bdist(li, x, z)
			if bd >= lim or bd >= 8.0:
				continue
			var w := lim - bd
			w *= w
			var pw := maxf(road_w, smoothstep(0.0, 1.0, e_out / maxf(e_out + bd, 0.001)))
			sw += w
			sp += w * (by[li] + MapPlan.PAD_LIFT)
			sc += w * (1.0 - smoothstep(MapPlan.PAD_FLAT, 8.0, bd)) * pw
		if sw <= 0.0:
			return h0
		return lerpf(h0, sp / sw, sc / sw)

	func bdist(li: int, x: float, z: float) -> float:
		var dx := x - bx[li]
		var dz := z - bz[li]
		var u := maxf(absf(dx * bfz[li] - dz * bfx[li]) - bhw[li], 0.0)
		var v := maxf(absf(dx * bfx[li] + dz * bfz[li]) - bhd[li], 0.0)
		return sqrt(u * u + v * v)

	## MapPlan.height(), the same arithmetic; also fills cor_d, road_y, box_d, wd, wlevel.
	func h(x: float, z: float) -> float:
		evals += 1
		var hh := base(x, z)
		water(x, z)
		if wd < 40.0:
			hh = lerpf(wlevel + 0.8, hh, smoothstep(0.0, 40.0, wd))
		for fl: PackedFloat32Array in flats:
			var ddx := maxf(maxf(fl[0] - x, x - fl[2]), 0.0)
			var ddz := maxf(maxf(fl[1] - z, z - fl[3]), 0.0)
			if ddx < fl[5] and ddz < fl[5]:
				hh = lerpf(fl[4], hh, smoothstep(0.0, fl[5], sqrt(ddx * ddx + ddz * ddz)))
		cor_d = 1000.0
		if near(x, z):
			cor_d = q_best
			road_y = road(x, z)
			hh = lerpf(road_y, hh, smoothstep(2.0, 26.0, cor_d))
		hh = pads(hh, x, z, cor_d)
		if wd < 3.0:
			hh = lerpf(wlevel - 1.4, hh, smoothstep(-3.0, 3.0, wd))
		if not exact:
			hh = MapPlan.height(x, z)   # only on the main thread (see Streamer.start)
		if x < bpx or x > bex or z < bpz or z > bez:
			hh = beyond(x, z, hh)
		return hh

	## Beyond the region's edge (nobody stands there; nothing of the plan): the land rises into hills and mountains
	## of different heights at different distances, so no straight line or square shows from the ground or the air.
	## It starts with no slope at the edge (no crease along it), and rivers leaving the map run on in their valley.
	func beyond(x: float, z: float, h0: float) -> float:
		var dx := maxf(maxf(bpx - x, x - bex), 0.0)
		var dz := maxf(maxf(bpz - z, z - bez), 0.0)
		var dout := sqrt(dx * dx + dz * dz)
		var n1 := noise.get_noise_2d(x * 0.3, z * 0.3) * 0.5 + 0.5
		var n2 := 1.0 - absf(noise.get_noise_2d(x * 0.9 + 300.0, z * 0.9))
		var n3 := noise.get_noise_2d(x * 0.45 - 700.0, z * 0.45) * 0.5 + 0.5
		var reach := 70.0 + 330.0 * n3
		var m := smoothstep(0.0, reach, dout) * (30.0 + 120.0 * n1) * (0.45 + 0.55 * n2)
		m += smoothstep(250.0, 900.0, dout) * 70.0 * (0.6 + 0.4 * n2)
		var hh := h0 + m
		# a river leaving the map: its valley floor and bed carry on outwards
		for i in exit_a.size():
			var a: Vector2 = exit_a[i]
			var b: Vector2 = exit_b[i]
			var q := Geometry2D.get_closest_point_to_segment(Vector2(x, z), a, b)
			var ed := q.distance_to(Vector2(x, z)) - exit_half[i]
			if ed < 60.0:
				var ey := exit_y[i]
				hh = lerpf(ey + 0.8, hh, smoothstep(0.0, 60.0, ed))
				if ed < 3.0:
					hh = lerpf(ey - 1.4, hh, smoothstep(-3.0, 3.0, ed))
		return hh

	## MapPlan.free_ground(), the same answer (trees, rocks and every other scatter ask this).
	func free_at(x: float, z: float, r: float = 0.0) -> bool:
		if not bounds.grow(-rim + r).has_point(Vector2(x, z)):
			return false
		if near(x, z) and q_d - scor[q_i] < r:
			return false
		water(x, z)
		if wd < r + 1.0:
			return false
		for rs: Rect2 in reserved:
			if rs.grow(r).has_point(Vector2(x, z)):
				return false
		var key := Vector2i(floori(x / 40.0), floori(z / 40.0))
		if lot_grid.has(key):
			var rows: Array = lot_grid[key]
			for li: int in rows:
				var dx := x - l_cx[li]
				var dz := z - l_cz[li]
				var u := absf(dx * l_fz[li] - dz * l_fx[li]) - l_w2[li]
				var v := absf(dx * l_fx[li] + dz * l_fz[li]) - l_d2[li]
				var ld := maxf(u, v) if (u <= 0.0 and v <= 0.0) else Vector2(maxf(u, 0.0), maxf(v, 0.0)).length()
				if ld < r:
					return false
		return true

	## The painted snow of the old ground (MapBuilder.ground_color) with rock where it is steep, bare earth on
	## the river bank and trodden snow in the ranch yard. The toon shader adds the drifts and the sparkle.
	func colour(x: float, z: float, y: float, ny: float, w_d: float, nn: Vector3 = Vector3.UP) -> Color:
		var n := noise.get_noise_2d(x * 2.3 + 100.0, z * 2.3)
		var c := SNOW_A.lerp(SNOW_B, clampf(n * 1.6 + 0.35, 0.0, 1.0))
		# the painter's light (from the south-west, high): slopes turned away from it get blue snow shadow, slopes
		# turned to it a warm white, so hills read from the air and from the road (fixed: the sun of the day
		# cycle lights the mesh on top of this)
		var rel := nn.dot(PAINT_LIGHT) - PAINT_LIGHT.y
		if rel < 0.0:
			c = c.lerp(SNOW_SHADE, clampf(-rel * 6.5, 0.0, 0.75))
		else:
			c = c.lerp(SNOW_LIT, clampf(rel * 5.0, 0.0, 0.45))
		var g := noise.get_noise_2d(x * 5.0 - 300.0, z * 5.0)
		if g > 0.32:
			c = c.lerp(GRASS, clampf((g - 0.32) * 3.0, 0.0, 0.55))
		var steep := smoothstep(0.17, 0.32, 1.0 - ny)   # rock only where it is steeper than about 3 in 4: snow lies on the rim's face
		if y > 46.0:
			# high ground: wind-blown rock shows through in patches
			steep = maxf(steep, smoothstep(46.0, 70.0, y) * smoothstep(-0.1, 0.25, g) * 0.8)
		if steep > 0.0:
			var rock := ROCK_A.lerp(ROCK_B, clampf(n * 2.0 + 0.5, 0.0, 1.0))
			if w_d < 6.0:
				rock = rock.lerp(EARTH, 0.45)
			c = c.lerp(rock, steep)
		if yard.has_point(Vector2(x, z)):
			c = c.lerp(MUD, 0.35)
		return c

	# ------------------------------------------------------------------------------------ the tile mesh
	func _pt(k: int) -> void:
		if _have[k] != 0:
			return
		@warning_ignore("integer_division")
		var b := k / _w
		var a := k - b * _w
		var hv := h(_lx + a * _s, _lz + b * _s)
		if _lod == 2 and cor_d < FAR_CELL * 1.42:
			hv = minf(hv, road_y - FAR_SINK)
		elif _lod == 1 and cor_d < MID_CELL * 1.42:
			hv = minf(hv, road_y - MID_SINK)
		elif _lod == 0 and cor_d > 0.0 and cor_d < KERB and box_d > KERB and wd > WBAND + KERB:
			# just outside a corridor a building pad may rise or fall faster than 1 m triangles can follow (the
			# plan blends a pad in from the corridor's very edge): a point this near keeps the road's height, so
			# no triangle that touches the corridor leans into it; the pad's own box stays exact
			if absf(hv - road_y) > 0.001:
				kerbed += 1
				hv = road_y
		_hh[k] = hv
		_cc[k] = cor_d
		_bb[k] = box_d
		_ww[k] = wd
		_have[k] = 1

	## The mesh of tile (tx, tz) at one level (0 exact, 1 mid, 2 far): {v, n, c, i (indices), solid (how many
	## indices are ground, the rest is the skirt), faces (triangle corners for collision; exact only), tris, cut
	## (cells cut fine), evals, ms, tx, tz, lod}.
	func tile(tx: int, tz: int, lod: int) -> Dictionary:
		var t0 := Time.get_ticks_usec()
		var e0 := evals
		var far := lod == 2
		var exact := lod == 0
		var cell := FAR_CELL if far else (NEAR_CELL if exact else MID_CELL)
		var s := cell / SUB
		var n := int(round(TILE / cell))
		var m := n * SUB
		var w := m + 2 * SUB + 1
		_w = w
		_lod = lod
		_s = s
		_lx = tx * TILE - SUB * s
		_lz = tz * TILE - SUB * s
		_have = PackedByteArray()
		_have.resize(w * w)
		_hh = PackedFloat32Array()
		_hh.resize(w * w)
		_cc = PackedFloat32Array()
		_cc.resize(w * w)
		_bb = PackedFloat32Array()
		_bb.resize(w * w)
		_ww = PackedFloat32Array()
		_ww.resize(w * w)
		# 1. every corner of the 4 m cells (with one ring of cells round the tile: the neighbours' cells)
		var nc := n + 2
		for cj in nc + 1:
			for ci in nc + 1:
				_pt(cj * SUB * w + ci * SUB)
		# 2. which cells are cut fine
		var big_r := cell * 0.7072
		var small_r := s * 0.7072
		var cut := PackedByteArray()
		cut.resize(nc * nc)
		var cut_n := 0
		var my_flats: Array = []
		if exact:
			for fl: PackedFloat32Array in flats:
				if fl[2] > _lx and fl[0] < _lx + (w - 1) * s and fl[3] > _lz and fl[1] < _lz + (w - 1) * s:
					my_flats.append(fl)
		for cj in nc:
			for ci in nc:
				var k00 := cj * SUB * w + ci * SUB
				var k10 := k00 + SUB
				var k01 := k00 + SUB * w
				var k11 := k01 + SUB
				var minc := minf(minf(_cc[k00], _cc[k10]), minf(_cc[k01], _cc[k11]))
				var maxc := maxf(maxf(_cc[k00], _cc[k10]), maxf(_cc[k01], _cc[k11]))
				var minw := minf(minf(_ww[k00], _ww[k10]), minf(_ww[k01], _ww[k11]))
				var maxw := maxf(maxf(_ww[k00], _ww[k10]), maxf(_ww[k01], _ww[k11]))
				var maybe := minw <= WBAND + big_r and maxw >= -WBAND - big_r
				if exact and not maybe:
					maybe = minc <= big_r and maxc > 2.0 - big_r
				if exact and not maybe:
					var minb := minf(minf(_bb[k00], _bb[k10]), minf(_bb[k01], _bb[k11]))
					var maxb := maxf(maxf(_bb[k00], _bb[k10]), maxf(_bb[k01], _bb[k11]))
					maybe = minb <= big_r and maxb > 1.5 - big_r
				var flat_cut := false
				if not my_flats.is_empty():
					var cx0 := _lx + ci * SUB * s
					var cz0 := _lz + cj * SUB * s
					for fl: PackedFloat32Array in my_flats:
						if cx0 < fl[2] and cx0 + cell > fl[0] and cz0 < fl[3] and cz0 + cell > fl[1] \
								and not (cx0 >= fl[0] and cx0 + cell <= fl[2] and cz0 >= fl[1] and cz0 + cell <= fl[3]):
							flat_cut = true
							break
				if not maybe and not flat_cut:
					# a cell lying wholly on the level road ground: plain only where the road's height is flat or one
					# straight grade over it (junctions, bends and vertical curves are smooth, not straight)
					if exact and maxc <= 2.0 - big_r and _bent(k00):
						cut[cj * nc + ci] = 1
						cut_n += 1
					continue
				var road_in := false
				var road_out := false
				var box_in := false
				var box_out := false
				var wet := false
				for b in SUB + 1:
					for a in SUB + 1:
						var k := k00 + b * w + a
						_pt(k)
						var c := _cc[k]
						if c <= small_r:
							road_in = true
						if c > 2.0 - small_r:
							road_out = true
						var bd := _bb[k]
						if bd <= small_r:
							box_in = true
						if bd > 1.5 - small_r:
							box_out = true
						if absf(_ww[k]) <= WBAND + small_r:
							wet = true
				var bent := exact and road_in and not road_out and _bent(k00)
				if flat_cut or wet or bent or (exact and ((road_in and road_out) or (box_in and box_out))):
					cut[cj * nc + ci] = 1
					cut_n += 1
		# 3. triangles
		_vid = PackedInt32Array()
		_vid.resize(w * w)
		_vid.fill(-1)
		_vk = PackedInt32Array()          # lattice place of every vertex
		var idx := PackedInt32Array()
		var loop := PackedInt32Array()
		for j in n:
			for i in n:
				var ci := i + 1
				var cj := j + 1
				var k00 := cj * SUB * w + ci * SUB
				if cut[cj * nc + ci] != 0:
					for b in SUB:
						for a in SUB:
							var k := k00 + b * w + a
							var va := _vertex(k)
							var vb := _vertex(k + 1)
							var vc := _vertex(k + w)
							var vd := _vertex(k + w + 1)
							idx.append(va)
							idx.append(vb)
							idx.append(vc)
							idx.append(vb)
							idx.append(vd)
							idx.append(vc)
					continue
				var cn := cut[(cj - 1) * nc + ci] != 0
				var cs := cut[(cj + 1) * nc + ci] != 0
				var cw := cut[cj * nc + ci - 1] != 0
				var ce := cut[cj * nc + ci + 1] != 0
				if not (cn or cs or cw or ce):
					var va := _vertex(k00)
					var vb := _vertex(k00 + SUB)
					var vc := _vertex(k00 + SUB * w)
					var vd := _vertex(k00 + SUB * w + SUB)
					idx.append(va)
					idx.append(vb)
					idx.append(vc)
					idx.append(vb)
					idx.append(vd)
					idx.append(vc)
					continue
				# a plain cell beside a cut one: a fan from its middle that takes the neighbour's extra points
				loop.clear()
				var step := 1 if cn else SUB
				for a in range(0, SUB, step):
					loop.append(k00 + a)
				step = 1 if ce else SUB
				for b in range(0, SUB, step):
					loop.append(k00 + SUB + b * w)
				step = 1 if cs else SUB
				for a in range(SUB, 0, -step):
					loop.append(k00 + SUB * w + a)
				step = 1 if cw else SUB
				for b in range(SUB, 0, -step):
					loop.append(k00 + b * w)
				@warning_ignore("integer_division")
				var kc := k00 + (SUB / 2) * w + SUB / 2
				_pt(kc)
				var vm := _vertex(kc)
				for q in loop.size():
					idx.append(vm)
					idx.append(_vertex(loop[q]))
					idx.append(_vertex(loop[(q + 1) % loop.size()]))
		var solid := idx.size()
		# 4. vertices: place, normal (slope of the plan's height), colour
		var count := _vk.size()
		var v := PackedVector3Array()
		v.resize(count)
		var nr := PackedVector3Array()
		nr.resize(count)
		var col := PackedColorArray()
		col.resize(count)
		for q in count:
			var k := _vk[q]
			@warning_ignore("integer_division")
			var b := k / w
			var a := k - b * w
			var fine := (a % SUB != 0) or (b % SUB != 0)
			if not fine:
				@warning_ignore("integer_division")
				var ci := a / SUB
				@warning_ignore("integer_division")
				var cj := b / SUB
				fine = cut[cj * nc + ci] != 0 or cut[cj * nc + ci - 1] != 0 or cut[(cj - 1) * nc + ci] != 0 or cut[(cj - 1) * nc + ci - 1] != 0
			var d := 1 if fine else SUB
			_pt(k - d)
			_pt(k + d)
			_pt(k - d * w)
			_pt(k + d * w)
			var nn := Vector3(_hh[k - d] - _hh[k + d], 2.0 * d * s, _hh[k - d * w] - _hh[k + d * w]).normalized()
			var x := _lx + a * s
			var z := _lz + b * s
			var y := _hh[k]
			v[q] = Vector3(x, y, z)
			nr[q] = nn
			col[q] = colour(x, z, y, nn.y, _ww[k], nn)
		# 5. the skirt round the tile
		var drop: float = SKIRT[lod]
		for side in 4:
			loop.clear()
			for i in n:
				var ci := i + 1
				var fine_edge := false
				var k0 := 0
				var dk := 0
				match side:
					0:   # north (z = tile start), walking east
						fine_edge = cut[1 * nc + ci] != 0 or cut[0 * nc + ci] != 0
						k0 = SUB * w + ci * SUB
						dk = 1
					1:   # east, walking south
						fine_edge = cut[ci * nc + n] != 0 or cut[ci * nc + n + 1] != 0
						k0 = ci * SUB * w + (n + 1) * SUB
						dk = w
					2:   # south, walking west
						fine_edge = cut[n * nc + (n + 1 - ci)] != 0 or cut[(n + 1) * nc + (n + 1 - ci)] != 0
						k0 = (n + 1) * SUB * w + (n + 2 - ci) * SUB
						dk = -1
					3:   # west, walking north
						fine_edge = cut[(n + 1 - ci) * nc + 1] != 0 or cut[(n + 1 - ci) * nc + 0] != 0
						k0 = (n + 2 - ci) * SUB * w + SUB
						dk = -w
				var st := 1 if fine_edge else SUB
				for a in range(0, SUB, st):
					loop.append(k0 + a * dk)
				if i == n - 1:
					loop.append(k0 + SUB * dk)
			var prev_top := -1
			var prev_low := -1
			for q in loop.size():
				var top := _vid[loop[q]]
				var low := v.size()
				v.append(v[top] - Vector3(0.0, drop, 0.0))
				nr.append(nr[top])
				col.append(col[top])
				if prev_top >= 0:
					idx.append(prev_top)
					idx.append(prev_low)
					idx.append(top)
					idx.append(top)
					idx.append(prev_low)
					idx.append(low)
				prev_top = top
				prev_low = low
		var out := {"v": v, "n": nr, "c": col, "i": idx, "solid": solid, "tris": int(idx.size() / 3.0), "cut": cut_n,
			"evals": evals - e0, "tx": tx, "tz": tz, "lod": lod}
		if exact:
			var faces := PackedVector3Array()
			faces.resize(solid)
			for q in solid:
				faces[q] = v[idx[q]]
			out["faces"] = faces
		out["ms"] = (Time.get_ticks_usec() - t0) / 1000.0
		return out

	## Does the plan's height bend inside the 4 m cell at k00 (more than BENT_TOL off its two plain triangles at
	## the middles of its edges and its diagonal)?
	func _bent(k00: int) -> bool:
		var kb := k00 + SUB
		var kc := k00 + SUB * _w
		var kd := kc + SUB
		var ha := _hh[k00]
		var hb := _hh[kb]
		var hc := _hh[kc]
		var hd := _hh[kd]
		@warning_ignore("integer_division")
		var m := SUB / 2
		var probes := PackedInt32Array([k00 + m, k00 + m * _w, k00 + m * _w + m, k00 + m * _w + SUB, kc + m])
		var want := PackedFloat32Array([(ha + hb) * 0.5, (ha + hc) * 0.5, (hb + hc) * 0.5, (hb + hd) * 0.5, (hc + hd) * 0.5])
		for q in 5:
			_pt(probes[q])
			if absf(_hh[probes[q]] - want[q]) > BENT_TOL:
				return true
		return false

	func _vertex(k: int) -> int:
		var q := _vid[k]
		if q < 0:
			q = _vk.size()
			_vid[k] = q
			_vk.append(k)
		return q


# ============================================================================================ tiles in the world
## Keeps the tiles: far meshes for the whole region, near meshes with collision round the camera, the players
## and the vehicles. Looks ten times a second and does nothing when nobody has moved to another place.
class Streamer extends Node3D:
	var shared: Dictionary
	var mat: Material
	var far_nodes: Dictionary = {}      # Vector2i -> MeshInstance3D (always there)
	var mid_nodes: Dictionary = {}      # Vector2i -> [MeshInstance3D, triangles]
	var near_nodes: Dictionary = {}     # Vector2i -> [MeshInstance3D, StaticBody3D, triangles, cut cells]: the exact tiles
	var jobs: Dictionary = {}           # Vector3i (x, z, level) -> worker task id
	var seen: Dictionary = {}           # instance id -> [place, msec] of a followed body at the last look (its speed)
	var unseen: Dictionary = {}         # exact tiles kept only for their collision (far from the camera): not drawn
	var results: Array = []
	var mutex := Mutex.new()
	var main_eval: Eval
	var far_tris := 0
	var far_ms := 0
	var check_line := ""
	var last_sig := -1
	var tile_ms: Array = []             # how long each near tile took (ms), for the tour
	var range_x := Vector2i.ZERO
	var range_z := Vector2i.ZERO
	var outer_v := PackedVector3Array()   # the mountain ring beyond the map: its corners (columns x rows)
	var outer_cols := 0
	var outer_rows := 0
	var _far_out: Array = []
	var _far_keys: Array = []
	var _near_out: Array = []
	var _near_keys: Array = []          # [Vector2i, level]

	func start(s: Dictionary) -> void:
		shared = s
		add_to_group("no_draw_lod")
		main_eval = Eval.new(shared)
		mat = _material()
		var b: Rect2 = shared["bounds"]
		range_x = Vector2i(floori(b.position.x / TILE), ceili(b.end.x / TILE) - 1)
		range_z = Vector2i(floori(b.position.y / TILE), ceili(b.end.y / TILE) - 1)
		# far meshes for the whole region, on all worker threads at once
		var t0 := Time.get_ticks_msec()
		_far_keys.clear()
		for tz in range(range_z.x, range_z.y + 1):
			for tx in range(range_x.x, range_x.y + 1):
				_far_keys.append(Vector2i(tx, tz))
		_far_out.resize(_far_keys.size())
		if bool(shared["exact"]):
			var gid := WorkerThreadPool.add_group_task(_far_job, _far_keys.size(), -1, true, "ground far tiles")
			WorkerThreadPool.wait_for_group_task_completion(gid)
		else:
			for q in _far_keys.size():
				_far_out[q] = main_eval.tile(_far_keys[q].x, _far_keys[q].y, 2)
		for q in _far_keys.size():
			var res: Dictionary = _far_out[q]
			var mi := _mesh_node(res, "F_%d_%d" % [res["tx"], res["tz"]])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			far_nodes[_far_keys[q]] = mi
			far_tris += int(res["tris"])
		_far_out.clear()
		far_ms = Time.get_ticks_msec() - t0
		# the ground where a new game starts (the ranch yard) is there before anybody stands on it
		var yard: Rect2 = shared["yard"]
		var at := Vector3(yard.get_center().x, 0.0, yard.get_center().y)
		settle(at, 0.0, SOLID_R)
		_outer()
		_edge_walls()
		var tm := Timer.new()
		tm.wait_time = 0.1
		tm.autostart = true
		tm.timeout.connect(_tick)
		add_child(tm)

	func _material() -> Material:
		var gm: Material = Toon.mat(Color("#dfe7f0"), 1.0)
		if Toon.shader():
			var sm := ShaderMaterial.new()
			sm.shader = Toon.shader()
			sm.set_shader_parameter("albedo", Color.WHITE)
			sm.set_shader_parameter("use_vertex_color", true)
			sm.set_shader_parameter("snow_receive", 0.55)
			sm.set_shader_parameter("rim_strength", 0.0)
			sm.set_shader_parameter("detail_mode", 1)
			gm = sm
		return gm

	## The mountains beyond the map: a ring of land round the tiles that rises into snowy ridges and ends in the
	## haze, so neither a driver on the rim nor a pilot ever sees the end of the world. Looks only (no collision).
	func _outer() -> void:
		var x0 := range_x.x * TILE
		var x1 := (range_x.y + 1) * TILE
		var z0 := range_z.x * TILE
		var z1 := (range_z.y + 1) * TILE
		var cols: Array = []   # [point on the edge of the tiles, outward direction]
		var step := 50.0
		var sides: Array = [[Vector2(x0, z0), Vector2(x1, z0), Vector2(0, -1)], [Vector2(x1, z0), Vector2(x1, z1), Vector2(1, 0)],
			[Vector2(x1, z1), Vector2(x0, z1), Vector2(0, 1)], [Vector2(x0, z1), Vector2(x0, z0), Vector2(-1, 0)]]
		for si in 4:
			var a: Vector2 = sides[si][0]
			var b: Vector2 = sides[si][1]
			var nrm: Vector2 = sides[si][2]
			var nxt: Vector2 = sides[(si + 1) % 4][2]
			var count := int(round(a.distance_to(b) / step))
			for i in count:
				cols.append([a.lerp(b, float(i) / count), nrm])
			for i in 6:
				cols.append([b, nrm.slerp(nxt, float(i) / 6.0).normalized()])
		var rows := [0.0, 30.0, 80.0, 150.0, 240.0, 360.0, 520.0, 720.0, 960.0]
		var nc := cols.size()
		var nrw := rows.size()
		var v := PackedVector3Array()
		v.resize(nc * nrw)
		for c in nc:
			var p: Vector2 = cols[c][0]
			var o: Vector2 = cols[c][1]
			for r in nrw:
				var d: float = rows[r]
				var x := p.x + o.x * d
				var z := p.y + o.y * d
				v[c * nrw + r] = Vector3(x, main_eval.h(x, z), z)   # the land beyond the edge, as the tiles have it
		var nr := PackedVector3Array()
		nr.resize(nc * nrw)
		var col := PackedColorArray()
		col.resize(nc * nrw)
		var idx := PackedInt32Array()
		for c in nc:
			var cn := (c + 1) % nc
			var cp := (c + nc - 1) % nc
			for r in nrw:
				var along := v[cn * nrw + r] - v[cp * nrw + r]
				var out := v[c * nrw + mini(r + 1, nrw - 1)] - v[c * nrw + maxi(r - 1, 0)]
				var nn := out.cross(along).normalized()
				if nn.y < 0.0:
					nn = -nn
				nr[c * nrw + r] = nn
				var q := v[c * nrw + r]
				col[c * nrw + r] = main_eval.colour(q.x, q.z, q.y, nn.y, 1000.0, nn)
				if r < nrw - 1:
					var a := c * nrw + r
					var b := cn * nrw + r
					idx.append(a)
					idx.append(a + 1)
					idx.append(b)
					idx.append(b)
					idx.append(a + 1)
					idx.append(b + 1)
		outer_v = v
		outer_cols = nc
		outer_rows = nrw
		var mi := _mesh_node({"v": v, "n": nr, "c": col, "i": idx}, "Mountains")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

	## Nobody leaves the map: four unseen walls 24 m inside its edge, half way up the rim.
	func _edge_walls() -> void:
		var b: Rect2 = (shared["bounds"] as Rect2).grow(-24.0)
		var sb := StaticBody3D.new()
		sb.name = "WorldEdge"
		sb.collision_layer = 1
		sb.collision_mask = 0
		for row: Array in [[Vector3(b.get_center().x, 300.0, b.position.y), Vector3(b.size.x + 8.0, 800.0, 4.0)], [Vector3(b.get_center().x, 300.0, b.end.y), Vector3(b.size.x + 8.0, 800.0, 4.0)],
				[Vector3(b.position.x, 300.0, b.get_center().y), Vector3(4.0, 800.0, b.size.y + 8.0)], [Vector3(b.end.x, 300.0, b.get_center().y), Vector3(4.0, 800.0, b.size.y + 8.0)]]:
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = row[1]
			cs.shape = box
			cs.position = row[0]
			sb.add_child(cs)
		add_child(sb)

	func _far_job(q: int) -> void:
		var ev := Eval.new(shared)
		var key: Vector2i = _far_keys[q]
		var res := ev.tile(key.x, key.y, 2)
		mutex.lock()
		_far_out[q] = res
		mutex.unlock()

	func _near_group_job(q: int) -> void:
		var ev := Eval.new(shared)
		var row: Array = _near_keys[q]
		var key: Vector2i = row[0]
		var res := ev.tile(key.x, key.y, int(row[1]))
		mutex.lock()
		_near_out[q] = res
		mutex.unlock()

	func _near_job(key: Vector2i, lod: int) -> void:
		var ev := Eval.new(shared)
		var res := ev.tile(key.x, key.y, lod)
		mutex.lock()
		results.append(res)
		mutex.unlock()

	func _mesh_node(res: Dictionary, nm: String) -> MeshInstance3D:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = res["v"]
		arrays[Mesh.ARRAY_NORMAL] = res["n"]
		arrays[Mesh.ARRAY_COLOR] = res["c"]
		arrays[Mesh.ARRAY_INDEX] = res["i"]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.name = nm
		mi.mesh = mesh
		mi.material_override = mat
		mi.add_to_group("no_draw_lod")
		return mi

	## Which mesh of a tile is drawn: the exact one if it is there, else the mid one, else the far one.
	func _show(key: Vector2i) -> void:
		var has_near := near_nodes.has(key) and not unseen.has(key)
		var has_mid := mid_nodes.has(key)
		if near_nodes.has(key):
			((near_nodes[key] as Array)[0] as MeshInstance3D).visible = has_near
		if has_mid:
			((mid_nodes[key] as Array)[0] as MeshInstance3D).visible = not has_near
		if far_nodes.has(key):
			(far_nodes[key] as MeshInstance3D).visible = not (has_near or has_mid)

	func _install(res: Dictionary) -> void:
		var key := Vector2i(int(res["tx"]), int(res["tz"]))
		var lod := int(res["lod"])
		if lod == 1:
			if mid_nodes.has(key):
				return
			var mm := _mesh_node(res, "M_%d_%d" % [key.x, key.y])
			mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mm)
			mid_nodes[key] = [mm, int(res["tris"])]
			_show(key)
			return
		if near_nodes.has(key):
			return
		var mi := _mesh_node(res, "N_%d_%d" % [key.x, key.y])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # it receives shadows; casting them doubled its triangles
		add_child(mi)
		var sb := StaticBody3D.new()
		sb.name = "S_%d_%d" % [key.x, key.y]
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.set_meta("surface", "snow")
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(res["faces"])
		var cs := CollisionShape3D.new()
		cs.shape = shape
		sb.add_child(cs)
		add_child(sb)
		near_nodes[key] = [mi, sb, int(res["tris"]), int(res["cut"])]
		tile_ms.append(float(res["ms"]))
		_show(key)

	func _drop(key: Vector2i, lod: int) -> void:
		if lod == 1:
			((mid_nodes[key] as Array)[0] as Node).queue_free()
			mid_nodes.erase(key)
		else:
			var row: Array = near_nodes[key]
			(row[0] as Node).queue_free()
			(row[1] as Node).queue_free()
			near_nodes.erase(key)
			unseen.erase(key)
		_show(key)

	func near_tris() -> int:
		var t := 0
		for key: Vector2i in near_nodes:
			t += int((near_nodes[key] as Array)[2])
		return t

	func mid_tris() -> int:
		var t := 0
		for key: Vector2i in mid_nodes:
			t += int((mid_nodes[key] as Array)[1])
		return t

	func _has_tile(key: Vector2i) -> bool:
		return key.x >= range_x.x and key.x <= range_x.y and key.y >= range_z.x and key.y <= range_z.y

	func _tile_dist(key: Vector2i, at: Vector3) -> float:
		var dx := maxf(maxf(key.x * TILE - at.x, at.x - (key.x + 1) * TILE), 0.0)
		var dz := maxf(maxf(key.y * TILE - at.z, at.z - (key.y + 1) * TILE), 0.0)
		return sqrt(dx * dx + dz * dz)

	func _tiles_round(at: Vector3, radius: float, into: Dictionary) -> void:
		for tz in range(floori((at.z - radius) / TILE), floori((at.z + radius) / TILE) + 1):
			for tx in range(floori((at.x - radius) / TILE), floori((at.x + radius) / TILE) + 1):
				var key := Vector2i(tx, tz)
				if _has_tile(key):
					var d := _tile_dist(key, at)
					if d <= radius and (not into.has(key) or d < float(into[key])):
						into[key] = d

	## Make the tiles round a point now (worker threads together, this thread waits): mid meshes within
	## `radius`, exact meshes with collision within `exact_radius`.
	func settle(at: Vector3, radius: float, exact_radius: float) -> void:
		_take_results(true)
		var want_mid := {}
		var want_exact := {}
		_tiles_round(at, radius, want_mid)
		_tiles_round(at, exact_radius, want_exact)
		_near_keys.clear()
		for key: Vector2i in want_exact:
			if not near_nodes.has(key):
				_near_keys.append([key, 0])
		for key: Vector2i in want_mid:
			if not mid_nodes.has(key) and not want_exact.has(key) and not near_nodes.has(key):
				_near_keys.append([key, 1])
		if _near_keys.is_empty():
			return
		_near_out.clear()
		_near_out.resize(_near_keys.size())
		if bool(shared["exact"]):
			var gid := WorkerThreadPool.add_group_task(_near_group_job, _near_keys.size(), -1, true, "ground tiles")
			WorkerThreadPool.wait_for_group_task_completion(gid)
		else:
			for q in _near_keys.size():
				var row: Array = _near_keys[q]
				_near_out[q] = main_eval.tile((row[0] as Vector2i).x, (row[0] as Vector2i).y, int(row[1]))
		for q in _near_keys.size():
			_install(_near_out[q])
		_near_out.clear()

	func _take_results(wait: bool) -> void:
		if wait:
			for jk: Vector3i in jobs:
				WorkerThreadPool.wait_for_task_completion(int(jobs[jk]))
			jobs.clear()
		mutex.lock()
		var got := results
		results = []
		mutex.unlock()
		for res: Dictionary in got:
			var jk := Vector3i(int(res["tx"]), int(res["tz"]), int(res["lod"]))
			if jobs.has(jk):
				WorkerThreadPool.wait_for_task_completion(int(jobs[jk]))
				jobs.erase(jk)
			_install(res)

	func _tick() -> void:
		if not results.is_empty():
			_take_results(false)
		var cam := get_viewport().get_camera_3d()
		var eyes: Array = []
		if cam != null:
			eyes.append(cam.global_position)
		# everybody who needs solid ground: [place, reach] - further ahead for the fast ones
		var bodies: Array = []
		var now := Time.get_ticks_msec()
		var sig := 17
		for p: Vector3 in eyes:
			sig = hash([sig, floori(p.x / 20.0), floori(p.z / 20.0)])
		for g: String in ["players", "vehicles", "ground_focus"]:
			for nd: Node in get_tree().get_nodes_in_group(g):
				if not (nd is Node3D) or not (nd as Node3D).is_inside_tree():
					continue
				var p := (nd as Node3D).global_position
				var id := nd.get_instance_id()
				var lead := 0.0
				if seen.has(id):
					var was: Array = seen[id]
					var dt := (now - int(was[1])) / 1000.0
					if dt > 0.02 and dt < 1.0:
						lead = minf(Vector2(p.x - (was[0] as Vector3).x, p.z - (was[0] as Vector3).z).length() / dt * LEAD_S, LEAD_MAX)
				seen[id] = [p, now]
				bodies.append([p, (SOLID_R if g == "players" or lead > 0.0 else PARKED_R) + lead])
				sig = hash([sig, floori(p.x / 20.0), floori(p.z / 20.0), floori(lead / 40.0)])
		# nobody went anywhere new (places rounded to 20 m) and nothing is being worked out: done
		if sig == last_sig and jobs.is_empty():
			return
		last_sig = sig
		if seen.size() > bodies.size() * 2 + 16:
			seen.clear()
		var want_exact := {}
		var want_mid := {}
		var eye_exact := {}
		for p: Vector3 in eyes:
			_tiles_round(p, EXACT_VIEW, eye_exact)
			_tiles_round(p, NEAR_R, want_mid)
		want_exact.merge(eye_exact)
		for row: Array in bodies:
			var p: Vector3 = row[0]
			_tiles_round(p, float(row[1]), want_exact)
			# whoever is over a tile that is not solid yet gets it at once (a teleport, a spawn)
			var under := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
			if _has_tile(under) and not near_nodes.has(under):
				var jk := Vector3i(under.x, under.y, 0)
				if jobs.has(jk):
					WorkerThreadPool.wait_for_task_completion(int(jobs[jk]))
					jobs.erase(jk)
					_take_results(false)
				if not near_nodes.has(under):
					_install(main_eval.tile(under.x, under.y, 0))
		# start the nearest missing tiles: exact ones first
		var missing: Array = []
		for key: Vector2i in want_exact:
			if not near_nodes.has(key) and not jobs.has(Vector3i(key.x, key.y, 0)):
				missing.append([float(want_exact[key]), key, 0])
		for key: Vector2i in want_mid:
			if not mid_nodes.has(key) and not eye_exact.has(key) and not jobs.has(Vector3i(key.x, key.y, 1)):
				missing.append([1000.0 + float(want_mid[key]), key, 1])
		if not missing.is_empty():
			missing.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
			for row: Array in missing:
				var key: Vector2i = row[1]
				var lod := int(row[2])
				if bool(shared["exact"]):
					if jobs.size() >= MAX_JOBS:
						break
					jobs[Vector3i(key.x, key.y, lod)] = WorkerThreadPool.add_task(_near_job.bind(key, lod), false, "ground tile")
				else:
					_install(main_eval.tile(key.x, key.y, lod))   # one a look, on this thread (the slow fallback)
					break
		# an exact tile further from the camera than EXACT_VIEW (kept solid for the player, a parked car or a friend)
		# is not drawn: its mid mesh is (fewer triangles; the mid mesh lies under every road)
		for key: Vector2i in near_nodes:
			var far_off := true
			for p: Vector3 in eyes:
				if _tile_dist(key, p) <= EXACT_VIEW + 15.0:
					far_off = false
					break
			if far_off != unseen.has(key):
				if far_off:
					unseen[key] = true
				else:
					unseen.erase(key)
				_show(key)
		# let go of what everybody has left
		var gone: Array = []
		for key: Vector2i in near_nodes:
			if want_exact.has(key):
				continue
			var keep := false
			for p: Vector3 in eyes:
				if _tile_dist(key, p) <= EXACT_VIEW + EXACT_KEEP:
					keep = true
					break
			if not keep:
				for row: Array in bodies:
					if _tile_dist(key, row[0]) <= float(row[1]) + EXACT_KEEP:
						keep = true
						break
			if not keep:
				gone.append([key, 0])
		for key: Vector2i in mid_nodes:
			if want_mid.has(key):
				continue
			var keep := false
			for p: Vector3 in eyes:
				if _tile_dist(key, p) <= KEEP_R:
					keep = true
					break
			if not keep:
				gone.append([key, 1])
		for row: Array in gone:
			_drop(row[0], int(row[1]))

	func _exit_tree() -> void:
		for jk: Vector3i in jobs:
			WorkerThreadPool.wait_for_task_completion(int(jobs[jk]))
		jobs.clear()
