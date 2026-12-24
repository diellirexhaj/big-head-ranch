class_name HomesTown
extends RefCounted
## The two new neighbourhoods of the homes seat: streets, lots, houses (HouseKit), Christmas decoration
## (HouseDecor), sidewalks, driveways, street lamps and name signs. Everything comes from the fixed tables
## below, so every player's PC builds exactly the same town.

const OFF := 13.5        # street centre line -> middle of the house
const WALK_IN := 4.3     # the sidewalk runs from here ...
const WALK_OUT := 5.8    # ... to here, measured from the street centre line
const SOUTH := Rect2(-158, 288, 318, 74)
const NORTH := Rect2(-26, -362, 191, 82)
const SOUTH_NAME := "Cinnamon Meadows"
const NORTH_NAME := "Hearthstone Terrace"

## Streets: [name, from, to, width, has sidewalks]
const STREETS := [
	["Riverside Road", Vector2(75, 254), Vector2(75, 300), 8.0, false],      # over the Riverside Bridge
	["Riverside Road", Vector2(75, 300), Vector2(75, 344.5), 8.0, true],
	["Butterscotch Drive", Vector2(-150, 307.5), Vector2(75, 307.5), 8.0, true],
	["Cranberry Lane", Vector2(-100, 344.5), Vector2(154, 344.5), 8.0, true],
	["Caramel Way", Vector2(-100, 307.5), Vector2(-100, 344.5), 7.0, true],
	["Holly Street", Vector2(0, -244), Vector2(0, -297.5), 8.0, false],
	["Holly Street", Vector2(0, -297.5), Vector2(0, -334.5), 8.0, true],
	["Toboggan Row", Vector2(-24, -297.5), Vector2(160, -297.5), 8.0, true],
	["Stocking Street", Vector2(-24, -334.5), Vector2(160, -334.5), 8.0, true],
	["Earmuff Lane", Vector2(160, -297.5), Vector2(160, -334.5), 7.0, true],
]

## Rows of lots: [from, to (the line through the middle of the houses), direction the fronts look (0 = +Z), lots]
const ROWS := [
	# ---- Cinnamon Meadows (south of Silverbell River)
	[Vector2(-144, 294), Vector2(62, 294), 0.0, 13],      # ends 2 m before the bridge block
	[Vector2(-144, 321), Vector2(-106, 321), PI, 2],
	[Vector2(-94, 321), Vector2(67, 321), PI, 10],
	[Vector2(-94, 331), Vector2(67, 331), 0.0, 10],
	[Vector2(114, 331), Vector2(148, 331), 0.0, 2],
	[Vector2(-94, 358), Vector2(148, 358), PI, 15],
	# ---- Hearthstone Terrace (north of Pinewood Heights)
	[Vector2(-22, -284), Vector2(-6, -284), PI, 1],
	[Vector2(6, -284), Vector2(154, -284), PI, 9],
	[Vector2(-22, -311), Vector2(-6, -311), 0.0, 1],
	[Vector2(6, -311), Vector2(154, -311), 0.0, 9],
	[Vector2(-22, -321), Vector2(-6, -321), PI, 1],
	[Vector2(6, -321), Vector2(154, -321), PI, 9],
	[Vector2(-22, -348), Vector2(-6, -348), 0.0, 1],
	[Vector2(6, -348), Vector2(110, -348), 0.0, 6],
	[Vector2(132, -348), Vector2(154, -348), 0.0, 1],
]

## Things that stood here before and stay: [centre, radius, name]. No lot may touch them.
const KEEP_OUT := [
	[Vector2(100, 318), 16.0, "the old farm south of the river"],
	[Vector2(-40, -330), 16.0, "the old farm in the north"],
	[Vector2(120, -345), 4.0, "the north windmill"],
	[Vector2(-120, 345), 4.0, "the south windmill"],
]
## Loose houses and groves of the older map passes are taken away inside these areas (never the landmarks).
const CLEAR := [Rect2(-160, 284, 322, 80), Rect2(-28, -364, 195, 92), Rect2(-11, -272, 22, 22)]
const LANDMARKS := ["RadioStation", "FunFair", "SnowmanPark", "ToyWorkshop", "TreeFarm", "IceHuts"]

static var _lots: Array = []
static var _road_rows: Array = []
static var _pines: Array = []


## Rows for the plug-in board (same shape as MapBuilder.SIDE_ROADS).
static func road_rows() -> Array:
	if _road_rows.is_empty():
		for s in STREETS:
			_road_rows.append([[s[1], s[2]], s[3], "asphalt"])
	return _road_rows


## Every lot: {x, z, yaw, w (lot width), n (house number for the kits), row, i, num (number on the mailbox)}.
static func lots() -> Array:
	if not _lots.is_empty():
		return _lots
	var n := 0
	for ri in ROWS.size():
		var row: Array = ROWS[ri]
		var a: Vector2 = row[0]
		var b: Vector2 = row[1]
		var count: int = row[3]
		var lot_w := a.distance_to(b) / float(count)
		for i in count:
			var c := a.lerp(b, (float(i) + 0.5) / float(count))
			_lots.append({"x": c.x, "z": c.y, "yaw": float(row[2]), "w": lot_w, "n": n, "row": ri, "i": i,
				"num": (ri + 1) * 100 + i * 2 + 1})
			n += 1
	return _lots


## Homes counted the way people count them: a row of three townhouses is three homes.
static func home_count() -> int:
	var c := 0
	for lot in lots():
		c += 3 if int(HouseKit.plan(int(lot.n)).type) == 4 else 1
	return c


static func build(root: Node3D) -> void:
	var t0 := Time.get_ticks_msec()
	var cleared := _clear_strays(root)
	var town := Node3D.new()
	town.name = "Homes"
	root.add_child(town)
	var ground := Props.vc_begin()
	var lamps: Array = []
	# one set of shared meshes per block of about 100 m (few draw calls, still culled by distance)
	var groups: Dictionary = {}
	var order: Array = []
	for lot: Dictionary in lots():
		var key := ("S%d" % int((float(lot.x) + 158.0) / 106.0)) if float(lot.z) > 0.0 else ("N%d" % int((float(lot.x) + 26.0) / 96.0))
		if not groups.has(key):
			groups[key] = []
			order.append(key)
		(groups[key] as Array).append(lot)
	for key: String in order:
		var block := Node3D.new()
		block.name = "Block" + key
		town.add_child(block)
		var glass := Props.vc_begin()
		var bodies: Dictionary = {}
		for lot: Dictionary in groups[key]:
			var node := _house(block, lot, glass, ground)
			var body := node.get_node_or_null("Body") as MeshInstance3D
			if body == null or body.mesh == null:
				continue
			# the walls of one row of houses become one mesh
			var rk: int = int(lot.row)
			if not bodies.has(rk):
				bodies[rk] = Props.vc_begin()
			(bodies[rk] as SurfaceTool).append_from(body.mesh, 0, node.transform)
			node.remove_child(body)
			body.free()
		for rk: int in bodies:
			var mi := Props.vc_commit(bodies[rk] as SurfaceTool, block, 1.0, 380.0)
			mi.name = "Bodies%d" % rk
		HouseDecor.flush(block)
		HouseKit.commit_glass(glass, block)
	# street lamps on the lot corners, alternating sides of the street
	for ri in ROWS.size():
		var row: Array = ROWS[ri]
		var a: Vector2 = row[0]
		var b: Vector2 = row[1]
		var count: int = row[3]
		var to_street := (OFF - 4.15) * (1.0 if is_zero_approx(float(row[2])) else -1.0)
		for i in count + 1:
			if i % 2 != (0 if is_zero_approx(float(row[2])) else 1):
				continue
			var c := a.lerp(b, float(i) / float(count))
			lamps.append(Vector3(c.x, 0, c.y + to_street))
	MapExpansion._lamps(town, lamps)
	_sidewalks(ground)
	_hydrants(ground)
	if not MapPlan.rehoused("windmillgreen"):   # --- rh1 seat --- on the new map the park stands on its own pad (rh1_town.gd)
		_park(town)
	var gm := Props.vc_commit(ground, town, 0.1, 340.0, false)
	gm.name = "WalksAndDrives"
	_signs(town)
	MapDressing.scatter(town, MapDressing.PP, _pines, 1.0, true, 300.0)
	_pines = []
	var kinds: Dictionary = {}
	for g in town.find_children("*", "GeometryInstance3D", true, false):
		var k: String = g.get_class() + ("+shadow" if (g as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else "")
		kinds[k] = int(kinds.get(k, 0)) + 1
	print("[homes] drawn pieces in the whole town: ", kinds)
	print("[homes] built %d houses (%d homes) in %d rows, %d lamps, cleared %d loose pieces, %d ms" % [
		lots().size(), home_count(), ROWS.size(), lamps.size(), cleared, Time.get_ticks_msec() - t0])


static func _house(block: Node3D, lot: Dictionary, glass: SurfaceTool, ground: SurfaceTool) -> Node3D:
	var x: float = lot.x
	var z: float = lot.z
	var n: int = lot.n
	var info := HouseKit.build(block, Vector3(x, MapBuilder.height(x, z), z), float(lot.yaw), n, glass)
	var node: Node3D = info.node
	var size: Vector3 = info.size
	var m: Dictionary = node.get_meta("home")
	var half: float = float(lot.w) * 0.5
	var dx := clampf(float(info.drive_x), -(half - 1.7), half - 1.7)
	m["drive_x"] = dx
	m["walk_z"] = OFF - WALK_OUT
	m["lot_w"] = float(lot.w)
	m["number"] = int(lot.num)
	node.set_meta("home", m)
	HouseDecor.decorate(node, n, Vector3(size.x, HouseKit.FOUND_Y + size.y, size.z))
	# driveway: from the garage door, from beside the house, or from the front wall - down to the street
	var door: Vector3 = info.door
	var z0 := door.z + 0.35
	if info.has("garage_z"):
		z0 = float(info.garage_z) + 0.05
	elif absf(dx) - 1.5 >= size.x * 0.5 + 0.15:
		z0 = -size.z * 0.5 + 1.2
	elif info.has("porch"):
		z0 = float((info.porch as Array)[1]) + 0.5
	var hx := node.transform
	var col := Color("#a4a6aa").darkened(0.05 * float(n % 3))
	var zz := z0
	while zz < OFF - 4.0 - 0.01:
		var l := minf(1.5, OFF - 4.0 - zz)
		var wp := hx * Vector3(dx, 0, zz + l * 0.5)
		wp.y = MapBuilder.height(wp.x, wp.z) + 0.03
		Props.vc_box(ground, Vector3(3.0, 0.12, l + 0.02), Transform3D(hx.basis, wp), col)
		zz += l
	# a tree on the back corner of most lots (one shared mesh for the whole town, no collider)
	if n % 4 != 3:
		var tp := hx * Vector3(half - 0.4, 0, -(size.z * 0.5 + 0.9))
		var ts := 1.25 + 0.14 * float((n * 7) % 5)
		_pines.append(MapDressing._xf(tp.x, tp.z, float(n) * 1.7, ts))
	return node


## Concrete sidewalks on both sides of every street, cut where another street crosses.
static func _sidewalks(ground: SurfaceTool) -> void:
	var mid := (WALK_IN + WALK_OUT) * 0.5
	for si in STREETS.size():
		var s: Array = STREETS[si]
		if not bool(s[4]):
			continue
		var a: Vector2 = s[1]
		var b: Vector2 = s[2]
		var length := a.distance_to(b)
		var dir := (b - a) / length
		var nrm := Vector2(-dir.y, dir.x)
		var basis := Basis(Vector3.UP, atan2(dir.x, dir.y))
		var pieces := int(ceilf(length / 2.0))
		var step := length / float(pieces)
		for side: float in [-1.0, 1.0]:
			for i in pieces:
				var p := a + dir * (step * (float(i) + 0.5)) + nrm * side * mid
				if _near_other_street(p, si, 1.0):
					continue
				var y := MapBuilder.height(p.x, p.y) + 0.03
				Props.vc_box(ground, Vector3(WALK_OUT - WALK_IN, 0.14, step - 0.03), Transform3D(basis, Vector3(p.x, y, p.y)),
					Color("#c3c5c8").darkened(0.04 * float(i % 2)))


static func _near_other_street(p: Vector2, skip: int, extra: float) -> bool:
	for sj in STREETS.size():
		if sj == skip:
			continue
		var o: Array = STREETS[sj]
		if MapBuilder._seg_dist(p, o[1], o[2]) < float(o[3]) * 0.5 + extra:
			return true
	return false


static func _signs(town: Node3D) -> void:
	# welcome boards at the two ways in
	MapBuilder._sign(town, Vector3(67.0, 0, 296.0), "Welcome to\n" + SOUTH_NAME, PI, 1.25, 2.6)
	MapBuilder._sign(town, Vector3(7.5, 0, -276.5), "Welcome to\n" + NORTH_NAME, 0.0, 1.25, 2.6)
	# a name board at the start of every street inside the neighbourhoods
	var done: Dictionary = {}
	for s in STREETS:
		if not bool(s[4]) or done.has(s[0]) or String(s[0]) in ["Riverside Road", "Holly Street"]:
			continue
		done[s[0]] = true
		var a: Vector2 = s[1]
		var b: Vector2 = s[2]
		var dir := (b - a).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var si := STREETS.find(s)
		var p := a + dir * (6.4 if _near_other_street(a, si, 1.0) else 2.6) + nrm * 6.4
		var q := b - dir * (6.4 if _near_other_street(b, si, 1.0) else 2.6) - nrm * 6.4
		var yaw := atan2(dir.x, dir.y) - PI * 0.5
		MapBuilder._sign(town, Vector3(p.x, 0, p.y), String(s[0]), yaw, 0.8, 2.3)
		MapBuilder._sign(town, Vector3(q.x, 0, q.y), String(s[0]), yaw + PI, 0.8, 2.3)


## Takes away the loose houses, mailboxes, yard pieces and tree groves that older map passes dropped inside the
## new neighbourhoods (they would stand inside the new houses). Landmarks are never touched.
static func _clear_strays(root: Node3D) -> int:
	var dense := root.get_node_or_null("Dressing/Dense")
	if dense == null:
		return 0
	var gone: Array = []
	var hidden := 0
	for c in dense.get_children():
		if String(c.name) in LANDMARKS:
			continue
		if c is MultiMeshInstance3D:
			var mmi := c as MultiMeshInstance3D
			var mm := mmi.multimesh
			if mm == null:
				continue
			for i in mm.instance_count:
				var t := mmi.transform * mm.get_instance_transform(i)
				if _in_clear(t.origin.x, t.origin.z):
					var it := mm.get_instance_transform(i)
					it.origin.y -= 90.0
					mm.set_instance_transform(i, it)
					hidden += 1
		elif c is Node3D and c.get_child_count() > 0:
			var p := (c as Node3D).position
			if p != Vector3.ZERO and _in_clear(p.x, p.z):
				gone.append(c)
	for c in gone:
		dense.remove_child(c)
		c.free()
	return gone.size() + hidden


static func _in_clear(x: float, z: float) -> bool:
	for r: Rect2 in CLEAR:
		if r.has_point(Vector2(x, z)):
			return true
	return false


## A red fire hydrant on every fourth lot corner that has no street lamp.
static func _hydrants(ground: SurfaceTool) -> void:
	var red := Color("#c9302c")
	for ri in ROWS.size():
		var row: Array = ROWS[ri]
		var a: Vector2 = row[0]
		var b: Vector2 = row[1]
		var count: int = row[3]
		var front := 1.0 if is_zero_approx(float(row[2])) else -1.0
		for i in count + 1:
			if i % 2 == (0 if front > 0.0 else 1) or (i + ri) % 4 > 1:
				continue
			var c := a.lerp(b, float(i) / float(count))
			var x := c.x
			var z := c.y + (OFF - 4.12) * front
			var o := Vector3(x, MapBuilder.height(x, z), z)
			Props.vc_box(ground, Vector3(0.24, 0.56, 0.24), Transform3D(Basis.IDENTITY, o + Vector3(0, 0.28, 0)), red)
			Props.vc_box(ground, Vector3(0.32, 0.07, 0.32), Transform3D(Basis.IDENTITY, o + Vector3(0, 0.5, 0)), red.darkened(0.15))
			Props.vc_box(ground, Vector3(0.14, 0.12, 0.14), Transform3D(Basis.IDENTITY, o + Vector3(0, 0.62, 0)), red)
			Props.vc_box(ground, Vector3(0.46, 0.12, 0.12), Transform3D(Basis.IDENTITY, o + Vector3(0, 0.36, 0)), red.darkened(0.15))


## Windmill Green: a small park with a playground beside the old windmill of Cinnamon Meadows.
static func _park(town: Node3D) -> void:
	var st := Props.vc_begin()
	var wood := Color("#8a5a35")
	var red := Color("#c8373a")
	var blue := Color("#3d6fb3")
	var steel := Color("#9aa3ad")
	# swing set
	var s := Vector3(-138.0, MapBuilder.height(-138.0, 338.0), 338.0)
	for side: float in [-1.0, 1.0]:
		Props.vc_beam(st, s + Vector3(side * 2.2, 0, -1.0), s + Vector3(side * 2.2, 2.5, 0), 0.12, red)
		Props.vc_beam(st, s + Vector3(side * 2.2, 0, 1.0), s + Vector3(side * 2.2, 2.5, 0), 0.12, red)
	Props.vc_beam(st, s + Vector3(-2.3, 2.5, 0), s + Vector3(2.3, 2.5, 0), 0.12, red)
	for sx: float in [-1.1, 1.1]:
		for c: float in [-0.25, 0.25]:
			Props.vc_beam(st, s + Vector3(sx + c, 2.5, 0), s + Vector3(sx + c, 0.6, 0), 0.03, steel)
		Props.vc_box(st, Vector3(0.62, 0.06, 0.3), Transform3D(Basis.IDENTITY, s + Vector3(sx, 0.57, 0)), wood)
	Props.collider_box(Vector3(4.6, 2.6, 0.4), Transform3D(Basis.IDENTITY, s + Vector3(0, 1.3, 0)), town)
	# slide: a little tower, a ladder and a yellow chute
	var q := Vector3(-132.0, MapBuilder.height(-132.0, 352.0), 352.0)
	for cx: float in [-0.5, 0.5]:
		for cz: float in [-0.5, 0.5]:
			Props.vc_box(st, Vector3(0.12, 2.2, 0.12), Transform3D(Basis.IDENTITY, q + Vector3(cx, 1.1, cz)), blue)
	Props.vc_box(st, Vector3(1.2, 0.1, 1.2), Transform3D(Basis.IDENTITY, q + Vector3(0, 1.6, 0)), wood)
	Props.vc_beam(st, q + Vector3(0.6, 1.55, 0), q + Vector3(3.8, 0.2, 0), 0.5, Color("#e8b23a"))
	for r in 4:
		Props.vc_box(st, Vector3(0.1, 0.06, 0.9), Transform3D(Basis.IDENTITY, q + Vector3(-0.62, 0.35 + 0.38 * float(r), 0)), steel)
	Props.collider_box(Vector3(1.3, 2.2, 1.3), Transform3D(Basis.IDENTITY, q + Vector3(0, 1.1, 0)), town)
	Props.collider_box(Vector3(3.2, 0.9, 0.6), Transform3D(Basis.IDENTITY, q + Vector3(2.2, 0.45, 0)), town)
	# benches looking at the playground
	for bn: Array in [[Vector2(-129.0, 340.0), -PI * 0.5], [Vector2(-129.0, 346.5), -PI * 0.5], [Vector2(-141.0, 346.0), PI * 0.5], [Vector2(-135.0, 357.5), PI]]:
		var bp: Vector2 = bn[0]
		var xf := Transform3D(Basis(Vector3.UP, float(bn[1])), Vector3(bp.x, MapBuilder.height(bp.x, bp.y), bp.y))
		Props.vc_box(st, Vector3(1.7, 0.08, 0.5), xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.46, 0)), wood)
		Props.vc_box(st, Vector3(1.7, 0.5, 0.08), xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.8, -0.24)), wood)
		for lx: float in [-0.7, 0.7]:
			Props.vc_box(st, Vector3(0.1, 0.46, 0.46), xf * Transform3D(Basis.IDENTITY, Vector3(lx, 0.23, 0)), Color("#3a3f4a"))
		Props.collider_box(Vector3(1.7, 0.9, 0.5), xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.45, 0)), town)
	var pm := Props.vc_commit(st, town, 0.3, 220.0)
	pm.name = "WindmillGreen"
	# the park's big Christmas tree, two snowmen, pines along the edge
	var hol := "res://assets/models/kenney/holiday-kit/"
	MapDressing.scatter(town, hol + "tree-decorated-snow.glb", [MapDressing._xf(-135.0, 345.0, 0.4, 5.5)], 0.35, true, 300.0)
	MapDressing.scatter(town, "res://assets/models/props/snowman_cartoon.glb",
		[MapDressing._xf(-142.5, 352.5, 2.2, 1.7), MapDressing._xf(-126.5, 334.0, -0.6, 1.3)], 0.35, false, 160.0)
	for tp: Vector2 in [Vector2(-147, 332), Vector2(-148, 344), Vector2(-146, 357), Vector2(-124, 358), Vector2(-110, 356), Vector2(-109, 331)]:
		_pines.append(MapDressing._xf(tp.x, tp.y, tp.x * 0.7, 1.5 + 0.1 * float(int(absf(tp.y)) % 4)))
	if MapBuilder.framed == "":   # --- rh1 seat --- re-housed: the new map's place sign (scripts/fronts/place_signs.gd) names it
		MapBuilder._sign(town, Vector3(-107.5, 0, 338.0), "Windmill Green", PI * 0.5, 0.9, 2.3)
