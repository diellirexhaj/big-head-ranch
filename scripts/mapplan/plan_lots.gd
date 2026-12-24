extends RefCounted
## Map package D (docs/full/MAP_PLAN.md 2.6, 2.7, 2.10): fills every lot of the new map from its kind.
## Called by plan_world.gd through build(root) when the new map is on. This file: the one loop over the lots and
## everything that lies in a yard (driveway, door path, mailbox with the house number, yard decoration, trees,
## pocket parks and small car parks). Helpers, all loaded by path (no class names):
##   plan_houses.gd    the building on a lot (house, shop, block, workshop, farm, ruin) and its front parts
##   plan_fences.gd    fences, hedges and low walls on the lot lines
##   plan_lot_cell.gd  the batches of one cell of lots     plan_lot_site.gd  one lot in its own frame
##
##   build(root)                every lot of the region
##   build_areas(root, rects)   only the lots whose middle lies in one of the rects (tours, tests)
##   info(lot_id)               what stands on a lot, for the "enter every building" work:
##                              {kind, family, door (world point on the floor in front of the door), yaw (the
##                              way the door looks), size (w, h, d), units, address, district, sign, sign_size}
##       from another file: load("res://scripts/mapplan/plan_lots.gd").call("info", lot_id)
##
## Rules kept here: a thing is only ever placed inside its own lot, at the height MapPlan gives; nothing asks
## "is this spot free". Everything comes from the lot's own row and one number per lot, so every PC builds the
## same town. Named places (kind "pad", or use "place:...") are left empty: their own builders stand there.
## Cost: lots are grouped into cells of CELL metres per district (see plan_lot_cell.gd); small parts stop being
## drawn beyond about 135 m, walls beyond about 430 m.

const Cell := preload("res://scripts/mapplan/plan_lot_cell.gd")
const Site := preload("res://scripts/mapplan/plan_lot_site.gd")
const Houses := preload("res://scripts/mapplan/plan_houses.gd")
const Fences := preload("res://scripts/mapplan/plan_fences.gd")

const PART := "PlanLots"
const CELL := 96.0
const DRIVE_COLS := ["#a4a6aa", "#8f9196", "#b3aca0", "#9c8f86"]
const KK := "res://assets/models/cartoon/kaykit-city-builder-bits/"
const CARS := [KK + "car_sedan.glb", KK + "car_hatchback.glb", KK + "car_stationwagon.glb"]
const SHED_COLS := ["#8a6a4c", "#a0522d", "#6f7f6a", "#b08a62", "#7f95a8", "#9a7350"]
const SWING_COLS := ["#c8362d", "#2f6b4a", "#2c4a7a", "#e0a43a"]
const DARK_IRON := Color("#2b2f36")
const STEP_MIN := 0.3          # a pad this much above / below its street at the box's front gets steps and a wall
const STONE_W := Color("#a7a29a")


# ============================================================================================ steps up or down to the street
## Where a lot's pad stands more than STEP_MIN above or below its street (the plan's `front_step`), the ground in
## front of the box ramps between the two within about a metre. That ramp is dressed as a stone retaining wall
## along the front with a flight of steps at the door: pad above the street -> a terrace (stone front, paved top)
## with steps down to the street; pad below -> a stone parapet at the street's level with steps down to the door.
static func _front_step(cell: Cell, s: Site) -> void:
	var step := float(s.d.get("front_step", 0.0))
	if absf(step) <= STEP_MIN:
		return
	var bl: Dictionary = s.d["bld"]
	var zf := float(bl["d"]) * 0.5
	var half := float(bl["w"]) * 0.5 + 1.2
	var door_x := 0.0
	if s.d.has("door"):
		var dw: Array = s.d["door"]
		door_x = clampf((s.xf.affine_inverse() * Vector3(float(dw[0]), s.xf.origin.y, float(dw[1]))).x, -half + 1.2, half - 1.2)
	# the ground's profile in front of the door, relative to the pad: where it leaves the pad (z_in) and where it
	# has reached the street's level, or stops changing (z_out)
	var prof: Array = []
	var z := zf
	while z <= zf + 7.0:
		prof.append([z, s.g(door_x, z).y - s.xf.origin.y])
		z += 0.25
	var z_in := -1.0
	var z_out := -1.0
	var far_y := float(prof[prof.size() - 1][1])
	for i in prof.size():
		var gy := float(prof[i][1])
		if z_in < 0.0 and absf(gy) > 0.06:
			z_in = maxf(zf, float(prof[i][0]) - 0.25)
		if z_in >= 0.0 and absf(gy - far_y) < 0.06:
			z_out = float(prof[i][0])
			break
	if z_in < 0.0 or z_out < 0.0:
		return
	z_out = maxf(z_out, z_in + 0.75)
	var drop := -far_y                          # how far the ground falls from the pad to beyond the ramp (+ = down)
	if absf(drop) <= STEP_MIN:
		return
	var n := maxi(2, int(ceilf(absf(drop) / 0.18)))
	var flight_w := 1.6
	if drop > 0.0:
		# pad above: a terrace (stone front, paved top) to z_wall, then the steps down over the rest of the ramp
		var z_wall := z_in + 0.3
		var low := 0.0
		for q: Array in prof:
			if float(q[0]) <= z_wall + 0.01:
				low = minf(low, float(q[1]))
		var bottom := low - 0.35
		var depth := z_wall - zf
		cell.box(Cell.BODY, Vector3(half * 2.0, 0.04 - bottom, depth), Transform3D(s.basis(), s.at(Vector3(0, (0.04 + bottom) * 0.5, zf + depth * 0.5))), STONE_W)
		cell.box(Cell.BODY, Vector3(half * 2.0 + 0.12, 0.08, 0.3), Transform3D(s.basis(), s.at(Vector3(0, 0.06, z_wall - 0.1))), STONE_W.lightened(0.12))
		Props.collider_box(Vector3(half * 2.0, 0.04 - bottom, depth), s.xf * Transform3D(Basis.IDENTITY, Vector3(0, (0.04 + bottom) * 0.5, zf + depth * 0.5)), cell.node, "stone")
		_flight(cell, s, door_x, z_wall, z_out, 0.0, -drop, n, flight_w)
	else:
		# pad below: a parapet at the top of the ramp (the street's side), open at the steps going down to the door
		var up := -drop
		var pz := z_out + 0.15
		for side: float in [-1.0, 1.0]:
			var x0 := door_x + side * (flight_w * 0.5 + 0.1)
			var x1 := side * half
			if (x1 - x0) * side < 0.5:
				continue
			var wl := absf(x1 - x0)
			var wc := (x0 + x1) * 0.5
			var gb := minf(s.g(wc, pz).y - s.xf.origin.y, up) - 0.4
			cell.box(Cell.BODY, Vector3(wl, up + 0.5 - gb, 0.32), Transform3D(s.basis(), s.at(Vector3(wc, (up + 0.5 + gb) * 0.5, pz))), STONE_W)
			cell.box(Cell.BODY, Vector3(wl + 0.06, 0.08, 0.42), Transform3D(s.basis(), s.at(Vector3(wc, up + 0.54, pz))), STONE_W.lightened(0.12))
			Props.collider_box(Vector3(wl, up + 0.5 - gb, 0.32), s.xf * Transform3D(Basis.IDENTITY, Vector3(wc, (up + 0.5 + gb) * 0.5, pz)), cell.node, "stone")
		_flight(cell, s, door_x, z_out, z_in, up, 0.0, n, flight_w)


## A flight of n steps from (z_a, height h_a) to (z_b, h_b), lot frame, heights relative to the pad: every tread a
## stone block whose top follows the straight line between the two ends and whose foot reaches 0.3 m into the
## ground under it (never more, so no step is a buried block; never less, so none floats).
static func _flight(cell: Cell, s: Site, x: float, z_a: float, z_b: float, h_a: float, h_b: float, n: int, w: float) -> void:
	var span := absf(z_b - z_a)
	var dir := signf(z_b - z_a)
	var tread := span / float(n)
	for i in n:
		var zc := z_a + dir * tread * (float(i) + 0.5)
		var top := lerpf(h_a, h_b, (float(i) + 1.0) / float(n))
		var gy := s.g(x, zc).y - s.xf.origin.y
		top = maxf(top, gy + 0.04)
		var bot := gy - 0.3
		cell.box(Cell.BODY, Vector3(w, top - bot, tread + 0.02), Transform3D(s.basis(), s.at(Vector3(x, (top + bot) * 0.5, zc))), STONE_W.darkened(0.04 * float(i % 2)))
		Props.collider_box(Vector3(w, 0.3, tread), s.xf * Transform3D(Basis.IDENTITY, Vector3(x, top - 0.15, zc)), cell.node, "stone")


static var last: Dictionary = {}        # numbers of the last build (tours print them)
static var split_lots := false          # test tours: one cell per lot, so the audit judges every lot on its own


# ============================================================================================ entry points
static func build(root: Node3D) -> void:
	build_areas(root, [])


## Builds the lots whose middle lies in one of `areas` (Rect2 in x / z; an empty list = the whole region).
## Safe to call more than once on the same root: the second call does nothing and returns the first's node.
static func build_areas(root: Node3D, areas: Array, only_kinds: Array = []) -> Node3D:
	if root == null:
		return null
	var top := MapPlan.part_root(root, PART)
	if top.has_meta("built"):
		return top
	top.set_meta("built", true)
	var t0 := Time.get_ticks_msec()
	var cells: Dictionary = {}
	var order: Array = []
	var counts: Dictionary = {}
	for lot: Dictionary in MapPlan.lots():
		var kind := String(lot["kind"])
		var place := kind == "pad" or String(lot.get("use", "")).begins_with("place:")
		if place and absf(float(lot.get("front_step", 0.0))) <= STEP_MIN:
			continue   # a named place: its own builder stands there
		if place and not only_kinds.is_empty():
			continue
		if not only_kinds.is_empty() and not only_kinds.has(kind):
			continue
		var x := float(lot["x"])
		var z := float(lot["z"])
		if not areas.is_empty():
			var inside := false
			for r: Rect2 in areas:
				if r.has_point(Vector2(x, z)):
					inside = true
					break
			if not inside:
				continue
		var district := String(lot.get("district", ""))
		var key := "%s_%d_%d" % [district, floori(x / CELL), floori(z / CELL)]
		if split_lots:
			key = "%s_%s" % [district, String(lot["id"])]
		if not cells.has(key):
			var c := Cell.new()
			c.key = key
			c.district = district
			c.split = split_lots
			cells[key] = c
			order.append(key)
		(cells[key] as Cell).lots.append(lot)
		counts[kind] = int(counts.get(kind, 0)) + 1
	var draws := 0
	var tris := 0
	var bulbs := 0
	var per_district: Dictionary = {}
	var prof: Dictionary = {}
	for key: String in order:
		var tc := Time.get_ticks_usec()
		var cell: Cell = cells[key]
		cell.node = Node3D.new()
		cell.node.name = key
		MapPlan.district_root(top, cell.district).add_child(cell.node)
		for lot: Dictionary in cell.lots:
			var t1 := Time.get_ticks_usec()
			var s := Site.new(lot)
			for cn: Array in lot["corners"]:
				cell.grow(float(cn[0]), float(cn[1]))
			_fill(cell, s)
			prof[s.kind] = int(prof.get(s.kind, 0)) + Time.get_ticks_usec() - t1
		var t2 := Time.get_ticks_usec()
		var res := cell.commit()
		prof["commit"] = int(prof.get("commit", 0)) + Time.get_ticks_usec() - t2
		draws += int(res.draws)
		tris += int(res.tris)
		bulbs += int(res.bulbs)
		var pd: Dictionary = per_district.get(cell.district, {"draws": 0, "tris": 0, "cells": 0, "lots": 0, "ms": 0})
		pd.ms = int(pd.ms) + (Time.get_ticks_usec() - tc) / 1000
		pd.draws = int(pd.draws) + int(res.draws)
		pd.tris = int(pd.tris) + int(res.tris)
		pd.cells = int(pd.cells) + 1
		pd.lots = int(pd.lots) + cell.lots.size()
		per_district[cell.district] = pd
	last = {"ms": Time.get_ticks_msec() - t0, "cells": order.size(), "draws": draws, "tris": tris, "bulbs": bulbs, "lots": counts, "districts": per_district}
	print("[lots] built %s in %d cells: %d drawn things, %d triangles, %d bulbs, %d ms" % [str(counts), order.size(), draws, tris, bulbs, int(last.ms)])
	for dk: String in per_district:
		print("[lots]   %s: %s" % [dk, str(per_district[dk])])
	var pms: Array = []
	for pk: String in prof:
		pms.append("%s %d ms" % [pk, int(prof[pk]) / 1000])
	print("[lots] build time by kind: ", ", ".join(pms), " | of that: ground heights %d ms (%d asked, %d from the memo, %d answered by the pad), yard models %d ms" % [Site.h_usec / 1000, Site.h_calls, Site.h_hits, Site.h_fast, Cell.models_usec / 1000])
	Site._hmemo.clear()
	return top


static func _fill(cell: Cell, s: Site) -> void:
	if s.kind == "pad" or s.use.begins_with("place:"):
		_front_step(cell, s)      # a named place: only the steps / retaining wall at its front, its builder does the rest
		return
	match s.kind:
		"house":
			Houses.house(cell, s)
			_house_yard(cell, s)
			Fences.house(cell, s)
		"shop":
			Houses.shop(cell, s)
			_shop_yard(cell, s)
		"block":
			if s.d.get("district", "") == "downtown":
				Houses.block(cell, s)
			else:
				Houses.row(cell, s)      # a block lot in a neighbourhood: a row of town houses
		"big":
			Houses.big(cell, s)
			Fences.big(cell, s)
		"rural":
			Houses.house(cell, s)
			_house_yard(cell, s)
			Houses.farm_yard(cell, s)
			Fences.farm(cell, s)
		"ruin":
			Houses.ruin(cell, s)
			Fences.ruin(cell, s)
		"pocket":
			_pocket(cell, s)
	if s.kind != "pocket":
		_front_step(cell, s)


## What stands on a lot ({} for an unknown or empty lot): {kind, family ("small house", "big house", "flat",
## "shop", "office", "workshop", "ruin", "park", "car park"), door (world point on the floor in front of the
## door), yaw (the way the door looks), size (width, height, depth of the building), units, address, district,
## sign (Transform3D of the board a shop sign goes on) and sign_size, barn / paddock on farms}.
## Tours: which lot kinds get the art seat's whole front recipe instead of our own front parts.
static func set_kit_facade(kinds: Array) -> void:
	Houses.kit_facade = kinds


static func info(lot_id: String) -> Dictionary:
	return Site.info(lot_id)


static func all_info() -> Dictionary:
	return Site.all_info()


# ============================================================================================ a house's yard
## True when p (the lot's own x / z) lies on the driveway or nearer than `margin` to it. segs: [[a, b, half width]].
static func _on_drive(p: Vector2, segs: Array, margin: float) -> bool:
	for sg: Array in segs:
		if Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1]).distance_to(p) < float(sg[2]) + margin:
			return true
	return false


static func _house_yard(cell: Cell, s: Site) -> void:
	var h := s.h
	if h.is_empty():
		return
	var p := HouseDecor.plan(s.n)
	var door: Vector3 = h["door"]
	var side := float(h["side"])
	var path_z := float(h["path_z"])
	var wall_z := float(h["wall_z"])
	var cols: Array = HouseDecor.LIGHT_COLS[int(p.light)]
	# ---- the driveway the plan gives the lot: from the dropped kerb straight in beside the house; a house with
	# a garage gets a paved court in front of the garage door that joins it
	var segs: Array = []
	var dcol := Color(String(DRIVE_COLS[s.n % DRIVE_COLS.size()]))
	if s.kind == "rural":
		dcol = Color("#9c958a")
	var drive_front_x := side * (s.hw - 2.4)
	if s.has_drive:
		var a := s.drive_start()
		var b := s.drive_b
		cell.ribbon(PackedVector2Array([s.w2(a.x, a.y), s.w2(b.x, b.y)]), s.drive_w, dcol, 0.06)
		segs.append([a, b, s.drive_w * 0.5])
		drive_front_x = s.drive_x_at(s.front_z)
		if bool(h.get("garage", false)):
			var gx := float(h["drive_x"])
			var gz := float(h["garage_z"])
			cell.ribbon(PackedVector2Array([s.w2(gx, gz + 0.03), s.w2(gx, gz + 3.4)]), 4.4, dcol, 0.066)
			cell.ribbon(PackedVector2Array([s.w2(gx, gz + 1.75), s.w2(s.drive_x_at(gz + 1.75), gz + 1.75)]), 3.3, dcol, 0.063)
			segs.append([Vector2(gx, gz), Vector2(gx, gz + 3.4), 2.2])
			segs.append([Vector2(gx, gz + 1.75), Vector2(s.drive_x_at(gz + 1.75), gz + 1.75), 1.65])
	h["drive_segs"] = segs
	h["drive_front_x"] = drive_front_x
	# ---- shovelled path from the door steps to the sidewalk (or to the driveway, where it meets it first)
	var pc: Color = [Color("#b7b2a9"), Color("#a9a59c"), Color("#a8644f")][int(p.path)]
	var path_end := s.reach(door.x)
	var z := path_z
	while z < path_end:
		if _on_drive(Vector2(door.x, z), segs, -0.25):
			path_end = z + 0.3
			h["path_joins_drive"] = true
			break
		z += 0.25
	if path_end - path_z > 0.4:
		cell.ribbon(PackedVector2Array([s.w2(door.x, path_z - 0.15), s.w2(door.x, path_end)]), 1.3, pc, 0.085)
		# little snow banks beside it
		var bz := path_z + 0.5
		var i2 := 0
		while bz < path_end - 0.4:
			for sx: float in [-1.0, 1.0]:
				if not _on_drive(Vector2(door.x + sx * 0.86, bz), segs, 0.3):
					var hgt := 0.22 + 0.07 * float((i2 + int(sx) + 3) % 3)
					cell.box(Cell.SNOWY, Vector3(0.36, hgt + 0.1, 1.02), Transform3D(s.basis(), s.g(door.x + sx * 0.86, bz, hgt * 0.5 - 0.05)), Color("#f4f7fb"))
			bz += 1.0
			i2 += 1
	h["path_end"] = path_end
	# ---- the yard piece, on the side of the lot the driveway leaves free
	var yx := clampf(-side * 5.6, s.cx - s.hw + 2.6, s.cx + s.hw - 2.6)
	if absf(yx - door.x) < 2.6:
		yx = -side * (s.hw - 2.8)
	var yz := minf(s.front_z - 2.9, wall_z + 6.0)
	_yard_piece(cell, s, int(p.theme), yx, yz, side, door.x, path_z, path_end, cols, int(p.box), segs)
	if bool(p.sled):
		cell.model(Cell.HOL + "sled.glb", s.gx(yx + 2.2 * side, yz - 1.6, 0.7, 1.9))
	# ---- mailbox with the house number, at the sidewalk on the inner side of the driveway
	var mx := drive_front_x - side * (s.drive_w * 0.5 + 0.7)
	if absf(mx - door.x) < 1.3:
		mx -= side * 1.5
	var mz := s.front_z - 0.4
	var tries := 0
	while tries < 6 and MapPlan.road_dist(s.w2(mx, mz).x, s.w2(mx, mz).y) < 0.5:
		mz -= 0.3      # a lot front cut by a curved corridor: the mailbox steps back onto the lot
		tries += 1
	var bcol := Color(String(HouseDecor.BOX_COLS[int(p.box)]))
	var mp := s.g(mx, mz)
	var mb := Transform3D(s.basis(), mp)
	cell.box(Cell.SNOWY, Vector3(0.1, 1.2, 0.1), mb * Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)), Color("#7a5236"))
	cell.box(Cell.SNOWY, Vector3(0.24, 0.26, 0.52), mb * Transform3D(Basis.IDENTITY, Vector3(0, 1.2, 0.06)), bcol)
	cell.box(Cell.DRY, Vector3(0.03, 0.2, 0.08), mb * Transform3D(Basis.IDENTITY, Vector3(0.135, 1.3, 0.18)), Color("#d9372d"))
	# the number plate is screwed to the post's street side
	cell.box(Cell.DRY, Vector3(0.4, 0.22, 0.03), mb * Transform3D(Basis.IDENTITY, Vector3(0, 0.8, 0.065)), Color("#f6f3ea"))
	cell.label(mb * Transform3D(Basis.IDENTITY, Vector3(0, 0.8, 0.085)), str(int(s.d.get("number", 0))))
	# ---- trees: one in a back corner of most yards, a second in the middle of the back on some, a small fir by
	# the house on some; a shed in the other back corner, a swing set on some, path lights on some
	if s.n % 4 != 3:
		var ts := 1.25 + 0.14 * float((s.n * 7) % 5)
		cell.model(MapDressing.PP, s.gx(s.cx - side * (s.hw - 2.6), s.back_z + 3.2, float(s.n) * 1.7, ts))
	if s.n % 3 == 0:
		cell.model(MapDressing.TT + "tree.glb", s.gx(s.cx + side * 1.2, s.back_z + 3.6, float(s.n) * 0.9, 2.2 + 0.2 * float(s.n % 3)))
	if s.kind == "house":
		if s.n % 3 != 2:
			_shed(cell, s, s.cx + side * (s.hw - 2.2), s.back_z + 2.3)
		if s.n % 5 == 1:
			_swing(cell, s, s.cx - side * 3.0, s.back_z + 8.0)
		_drive_car(cell, s, h)
		if s.n % 3 == 1 and path_end - path_z > 2.5:
			var lz := path_z + 0.9
			while lz < path_end - 0.6:
				for sx: float in [-1.0, 1.0]:
					if not _on_drive(Vector2(door.x + sx * 1.0, lz), segs, 0.3):
						cell.box(Cell.DRY, Vector3(0.09, 0.5, 0.09), Transform3D(s.basis(), s.g(door.x + sx * 1.0, lz, 0.22)), DARK_IRON)
						cell.box(Cell.DRY, Vector3(0.16, 0.08, 0.16), Transform3D(s.basis(), s.g(door.x + sx * 1.0, lz, 0.5)), DARK_IRON)
						cell.bulb(s.g(door.x + sx * 1.0, lz, 0.42), "#ffd9a0", 0.9)
				lz += 2.2
	if s.n % 5 == 1:
		cell.model(Cell.HOL + "tree-snow-a.glb", s.gx(-side * (float(h["w"]) * 0.5 + 1.6), wall_z + 0.4, float(s.n), 2.0))
	if s.n % 6 == 2:
		cell.model(Cell.HOL + "snow-pile.glb", s.gx(-side * 2.6, s.front_z - 1.3, float(s.n), 1.7))


## A car in about half the driveways: in front of the garage door, or halfway up the driveway.
static func _drive_car(cell: Cell, s: Site, h: Dictionary) -> void:
	if not s.has_drive or (s.n * 7 + 3) % 10 >= 5:
		return
	var cx := 0.0
	var cz := 0.0
	if bool(h.get("det_garage", false)):
		cz = float(h["det_garage_z"]) + 3.0
		cx = float(h["det_garage_x"])
	elif bool(h.get("garage", false)):
		cx = float(h["drive_x"])
		cz = float(h["garage_z"]) + 2.6
	else:
		cz = s.drive_b.y + 2.6
		cx = s.drive_x_at(cz)
	if cz + 2.4 > s.front_z - 0.3:
		return
	var turn := PI if (s.n / 3) % 2 == 0 else 0.0
	cell.model(CARS[s.n % CARS.size()], s.gx(cx, cz, turn, 4.0, 0.02))
	Props.collider_box(Vector3(1.9, 1.5, 4.3), Transform3D(s.basis(), s.g(cx, cz, 0.8)), cell.node)


## A garden shed on a small base that takes up the slope: plank walls, a door, a pent roof.
static func _shed(cell: Cell, s: Site, x: float, z: float) -> void:
	var w := 2.6
	var d := 2.2
	var lo := INF
	var hi := -INF
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var gy := s.g(x + sx * w * 0.5, z + sz * d * 0.5).y
			lo = minf(lo, gy)
			hi = maxf(hi, gy)
	var base := s.g(x, z)
	base.y = hi + 0.05
	var bx := Transform3D(s.basis(), base)
	var col := Color(String(SHED_COLS[s.n % SHED_COLS.size()]))
	# its base: from below the lowest ground up inside the shed's walls (a foundation, not a buried block)
	cell.box(Cell.BODY, Vector3(w - 0.08, hi - lo + 0.8, d - 0.08), bx * Transform3D(Basis.IDENTITY, Vector3(0, -(hi - lo + 0.3) * 0.5 + 0.25, 0)), Color("#8f8a80"))
	cell.box(Cell.BODY, Vector3(w, 2.0, d), bx * Transform3D(Basis.IDENTITY, Vector3(0, 1.0, 0)), col)
	for i in 5:
		cell.box(Cell.DRY, Vector3(0.04, 1.9, 0.03), bx * Transform3D(Basis.IDENTITY, Vector3(-w * 0.5 + w * (float(i) + 0.5) / 5.0, 0.95, d * 0.5 + 0.015)), col.darkened(0.18))
	cell.box(Cell.DRY, Vector3(0.9, 1.75, 0.05), bx * Transform3D(Basis.IDENTITY, Vector3(0.4, 0.88, d * 0.5 + 0.03)), col.darkened(0.3))
	cell.box(Cell.SNOWY, Vector3(w + 0.4, 0.12, d + 0.5), bx * Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0, 2.18, 0)), Color("#5a4a44"))
	Props.collider_box(Vector3(w, 2.2, d), bx * Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)), cell.node)


## A swing set: two A-frames, a top bar, two seats on chains.
static func _swing(cell: Cell, s: Site, x: float, z: float) -> void:
	var base := s.g(x, z)
	var bx := Transform3D(s.basis(PI * 0.5), base)
	var c := Color(String(SWING_COLS[s.n % SWING_COLS.size()]))
	for ex: float in [-1.4, 1.4]:
		for lz: float in [-0.7, 0.7]:
			cell.beam(Cell.SNOWY, bx * Vector3(ex, -0.1, lz), bx * Vector3(ex, 2.1, 0.0), 0.08, c)
	cell.beam(Cell.SNOWY, bx * Vector3(-1.5, 2.1, 0), bx * Vector3(1.5, 2.1, 0), 0.09, c)
	for sx: float in [-0.6, 0.6]:
		for cx2: float in [-0.22, 0.22]:
			# a chain hangs: two thin crossed strips, not a post (a post must reach the ground)
			var ca := bx * Vector3(sx + cx2, 2.05, 0)
			var cb := bx * Vector3(sx + cx2, 0.5, 0)
			var ox := bx.basis.x * 0.02
			var oz := bx.basis.z * 0.02
			cell.quad(Cell.DRY, ca - ox, ca + ox, cb + ox, cb - ox, Color("#6d737d"), bx.basis.z)
			cell.quad(Cell.DRY, ca - oz, ca + oz, cb + oz, cb - oz, Color("#6d737d"), bx.basis.x)
		cell.box(Cell.SNOWY, Vector3(0.5, 0.05, 0.22), bx * Transform3D(Basis.IDENTITY, Vector3(sx, 0.48, 0)), Color("#8a5a35"))


## The ten Christmas yard pieces of HouseDecor (homes seat), placed on the plan's ground.
static func _yard_piece(cell: Cell, s: Site, theme: int, yx: float, yz: float, side: float, door_x: float, path_z: float, path_end: float, cols: Array, box_i: int, segs: Array) -> void:
	var hol := Cell.HOL
	var props := Cell.PROPS
	match theme:
		0:
			cell.model(props + "snowman_cartoon.glb", s.gx(yx - 0.8 * side, yz, 0.2, 1.25))
			cell.model(props + "snowman_cartoon.glb", s.gx(yx + 0.45 * side, yz + 0.35, -0.3, 0.95))
			cell.model(props + "snowman_cartoon.glb", s.gx(yx + 1.35 * side, yz - 0.1, 0.5, 0.62))
		1:
			cell.model(hol + "reindeer.glb", s.gx(yx - 0.8, yz, 0.5, 2.0))
			cell.model(hol + "reindeer.glb", s.gx(yx + 0.9, yz + 0.2, -0.4, 1.7))
		2:
			var cz := path_z + 0.4
			var ci := 0
			while cz < path_end - 0.5:
				for sx: float in [-1.0, 1.0]:
					if not _on_drive(Vector2(door_x + sx * 1.2, cz), segs, 0.3):
						cell.model(hol + ("candy-cane-red.glb" if (ci + int(sx) + 2) % 2 == 0 else "candy-cane-green.glb"), s.gx(door_x + sx * 1.2, cz, sx * 0.4, 2.0))
				cz += 1.15
				ci += 1
			cell.model(hol + "candy-cane-red.glb", s.gx(yx, yz, 0.3, 3.4))
		3:
			cell.model(props + "gift_pile.glb", s.gx(yx, yz, 0.4, 1.4))
			cell.model(hol + "present-a-cube.glb", s.gx(yx + 1.25, yz + 0.3, 0.7, 2.0))
			cell.model(hol + "present-b-round.glb", s.gx(yx - 1.2, yz - 0.2, 0.2, 2.0))
		4:
			cell.model(hol + "tree-decorated-snow.glb", s.gx(yx, yz, 0.0, 2.3))
			var tb := s.g(yx, yz)
			for j in 16:
				var t := float(j) / 15.0
				var a := float(j) * 2.4
				cell.bulb(tb + Vector3(cos(a), 0, sin(a)) * (0.85 * (1.0 - t) + 0.08) + Vector3(0, 0.45 + 1.9 * t, 0), String(cols[j % cols.size()]), 0.9)
			cell.bulb(tb + Vector3(0, 2.55, 0), "#ffd166", 2.0)
		5:
			cell.model(hol + "sled-long.glb", s.gx(yx, yz, PI * 0.5 * side, 2.4))
			cell.model(hol + "present-a-rectangle.glb", s.gx(yx, yz, 0.3, 1.5, 0.45))
			cell.model(hol + "reindeer.glb", s.gx(yx + 2.1 * side, yz, PI * 0.5 * side, 1.9))
		6:
			for j in 8:
				cell.box(Cell.DRY, Vector3(0.11, 0.4, 0.11), Transform3D(s.basis(), s.g(yx, yz, 0.2 + 0.4 * float(j))), Color("#c8362d") if j % 2 == 0 else Color("#f6f3ea"))
			var sc := s.g(yx, yz + 0.05, 3.5)
			var right := s.xf.basis.x
			cell.bulb(sc, "#ffd166", 2.6)
			for j in 5:
				var a := TAU * float(j) / 5.0 + PI * 0.5
				cell.bulb(sc + right * cos(a) * 0.42 + Vector3(0, sin(a) * 0.42, 0), "#ffd166", 1.6)
				cell.bulb(sc + right * cos(a) * 0.72 + Vector3(0, sin(a) * 0.72, 0), "#fff0c8", 1.0)
		7:
			cell.model(hol + "snow-bunker.glb", s.gx(yx, yz, 0.0, 2.3))
			cell.model(hol + "snow-pile.glb", s.gx(yx - 1.5 * side, yz + 0.3, 0.8, 1.6))
			cell.box(Cell.DRY, Vector3(0.06, 1.7, 0.06), Transform3D(s.basis(), s.g(yx + 0.9 * side, yz - 0.3, 0.8)), Color("#7a5236"))
			cell.box(Cell.DRY, Vector3(0.5, 0.3, 0.03), Transform3D(s.basis(), s.g(yx + 0.9 * side + 0.28, yz - 0.3, 1.5)), Color(String(HouseDecor.BOX_COLS[box_i])))
		8:
			if path_end - path_z > 2.0:
				cell.model(hol + "nutcracker.glb", s.gx(door_x - 1.25, path_z + 0.5, 0.0, 2.6))
				cell.model(hol + "nutcracker.glb", s.gx(door_x + 1.25, path_z + 0.5, 0.0, 2.6))
			cell.model(hol + "lantern.glb", s.gx(yx, yz, 0.3, 2.2))
		_:
			cell.model(hol + "gingerbread-man.glb", s.gx(yx - 0.6, yz, 0.15, 2.4))
			cell.model(hol + "gingerbread-woman.glb", s.gx(yx + 0.6, yz, -0.15, 2.4))
			cell.model(hol + "candy-cane-green.glb", s.gx(yx - 1.5, yz + 0.2, 0.0, 2.2))
			cell.model(hol + "candy-cane-red.glb", s.gx(yx + 1.5, yz + 0.2, 0.0, 2.2))


# ============================================================================================ in front of a shop
static func _shop_yard(cell: Cell, s: Site) -> void:
	var h := s.h
	if h.is_empty():
		return
	# the strip between the shop front and the sidewalk is paved, like the sidewalk itself
	var wall_z := float(h["wall_z"])
	var end_z := s.reach(0.0)
	var w := float(h["w"])
	var col := Color("#b9b6b0").darkened(0.04 * float(s.n % 3))
	var x := -w * 0.5 + 0.6
	var k := 0
	while x < w * 0.5 - 0.5:
		var wd := minf(1.2, w * 0.5 - x)
		cell.ribbon(PackedVector2Array([s.w2(x + wd * 0.5, wall_z - 0.05), s.w2(x + wd * 0.5, end_z)]), wd + 0.02, col.darkened(0.03 * float(k % 2)), 0.05, 0.15)
		x += 1.2
		k += 1


# ============================================================================================ pocket parks and small car parks
static func _pocket(cell: Cell, s: Site) -> void:
	var w := s.hw * 2.0
	var x0 := s.cx - s.hw
	if s.use.begins_with("parking"):
		# a small car park: asphalt, marked bays, a low kerb down both sides, a blue P sign
		var mouth := s.reach(s.cx)
		# one sheet of asphalt from the back to the front (the ground asked every 1.5 m)
		cell.ribbon(PackedVector2Array([s.w2(s.cx, s.back_z + 0.2), s.w2(s.cx, s.front_z - 0.2)]), w - 1.0, Color("#55585f"), 0.05, 0.12, 1.5)
		cell.ribbon(PackedVector2Array([s.w2(s.cx, s.front_z - 0.6), s.w2(s.cx, mouth)]), 4.0, Color("#55585f"), 0.05, 0.12)
		for i in 5:
			var bx := x0 + 0.8 + (w - 1.6) * float(i) / 4.0
			cell.ribbon(PackedVector2Array([s.w2(bx, s.back_z + 1.0), s.w2(bx, s.back_z + 6.0)]), 0.14, Color("#e9e6dc"), 0.075, 0.02)
		for sx: float in [-1.0, 1.0]:
			var ex := s.cx + sx * (s.hw - 0.25)
			var cnt := int((s.front_z - s.back_z) / 2.0)
			for i in cnt:
				var z0 := s.back_z + 0.3 + (s.front_z - s.back_z - 0.6) * float(i) / float(cnt)
				var z1 := s.back_z + 0.3 + (s.front_z - s.back_z - 0.6) * float(i + 1) / float(cnt)
				cell.slab(Cell.SNOWY, s.g(ex, z0, 0.1), s.g(ex, z1, 0.1), 0.34, 0.3, Color("#9da3ab"))
		cell.box(Cell.DRY, Vector3(0.12, 2.5, 0.12), Transform3D(s.basis(), s.g(x0 + 0.9, s.front_z - 0.9, 1.15)), Color("#3a3f4a"))
		cell.box(Cell.DRY, Vector3(0.62, 0.62, 0.06), Transform3D(s.basis(), s.g(x0 + 0.9, s.front_z - 0.85, 2.2)), Color("#2c4a7a"))
		cell.label(Transform3D(s.basis(), s.g(x0 + 0.9, s.front_z - 0.81, 2.2)), "P", 120, Color("#f6f3ea"))
		s.note("car park", Vector3(s.cx, 0, s.front_z - 1.0), Vector3(w, 0.0, s.front_z - s.back_z))
		return
	# a pocket park: a gravel path to a bench under a tree, a lantern or a snowman, a hedge or low wall round it
	var end_z := s.reach(s.cx)
	cell.ribbon(PackedVector2Array([s.w2(s.cx, end_z), s.w2(s.cx, s.back_z + 5.0)]), 1.6, Color("#c9bfae"), 0.07)
	var back := s.back_z + 3.2
	var wood := Color("#8a5a35")
	var bxf := Transform3D(s.basis(), s.g(s.cx, back + 0.9))
	cell.box(Cell.SNOWY, Vector3(1.7, 0.08, 0.5), bxf * Transform3D(Basis.IDENTITY, Vector3(0, 0.46, 0)), wood)
	cell.box(Cell.SNOWY, Vector3(1.7, 0.5, 0.08), bxf * Transform3D(Basis.IDENTITY, Vector3(0, 0.8, -0.24)), wood)
	for lx: float in [-0.7, 0.7]:
		cell.box(Cell.DRY, Vector3(0.1, 0.56, 0.46), bxf * Transform3D(Basis.IDENTITY, Vector3(lx, 0.18, 0)), Color("#3a3f4a"))
	Props.collider_box(Vector3(1.7, 0.9, 0.5), bxf * Transform3D(Basis.IDENTITY, Vector3(0, 0.45, 0)), cell.node)
	var tree: String = [MapDressing.PP, MapDressing.TT + "tree_large.glb", Cell.HOL + "tree-decorated-snow.glb", MapDressing.TT + "tree.glb"][s.n % 4]
	var tsc: float = [1.6, 2.2, 3.4, 2.6][s.n % 4]
	cell.model(tree, s.gx(s.cx - 2.4, back, float(s.n), tsc))
	if s.n % 2 == 0:
		cell.model(Cell.HOL + "lantern.glb", s.gx(s.cx + 2.3, back + 1.5, 0.4, 2.4))
	else:
		cell.model(Cell.PROPS + "snowman_cartoon.glb", s.gx(s.cx + 2.4, back + 2.5, -0.5, 1.3))
	if s.n % 3 == 0:
		cell.model(Cell.HOL + "snow-pile.glb", s.gx(s.cx + 2.6, s.front_z - 3.0, 0.3, 1.8))
	Fences.park(cell, s)
	s.note("park", Vector3(s.cx, 0, s.front_z - 1.0), Vector3(w, 0.0, s.front_z - s.back_z))
