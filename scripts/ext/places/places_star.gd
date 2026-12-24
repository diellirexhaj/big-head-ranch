class_name PlacesStar
extends RefCounted
## Places seat: Starfall House, Wendell Goldpine's hidden mansion behind Larkspur Ridge (design 14, chapters 7
## and 8). On its pad (MapPlan.anchor("mansion"): +Z looks down the forecourt to the lane's turning circle).
## Grand and lonely: a stone-and-timber lodge with warm windows, a portico, a hall two storeys high with the
## model of Hollowbrook rebuilt in miniature, the library (the lens under a cloth), the dining room, the kitchen
## with its own door (Mrs. Finch), and the workshop where Grandpa is found. The unsigned lane's gate stands after
## the bend (shut for cars until chapter 7 is done); the hidden strip lies south-east with a lit path up.

const K := preload("res://scripts/ext/places/places_kit.gd")
const ART := "res://assets/models/full/art/"
const FL := 0.04          # floor top inside: just above the pad (the story's people stand at the ground height)
const CEIL := 5.6         # rooms' ceiling
const HALL_H := 9.4       # the hall goes up two storeys

static var root: Node3D = null
static var xf := Transform3D.IDENTITY
static var lane_leaves: Array = []
static var lane_body: StaticBody3D = null
static var lens_cloth: Node3D = null
static var strip_area: Area3D = null
static var kitchen_door := Vector3.ZERO
static var strip_park := Vector3.ZERO
static var lens_spot := Vector3.ZERO


static func build(world: Node3D) -> void:
	lane_leaves.clear()
	root = Node3D.new()
	root.name = "StarfallHouse"
	world.add_child(root)
	xf = MapPlan.anchor("mansion")
	var n := Node3D.new()
	n.name = "House"
	root.add_child(n)
	n.transform = xf
	_house(n)
	_rooms(n)
	_forecourt(n)
	_lane_gate()
	_strip()
	kitchen_door = xf * Vector3(28.6, FL, -7.0)
	lens_spot = xf * Vector3(-21.0, FL, -9.0)
	Spots.put("sf_hall", xf * Vector3(-5.5, FL, 5.0))
	Spots.put("sf_workshop", xf * Vector3(-20.0, FL, -7.5))
	Spots.put("sf_kitchen", kitchen_door)
	Spots.put("sf_gate", xf * Vector3(0, 0, 27.0))


# ================================================================================ the house
static func _house(n: Node3D) -> void:
	var k := K.new()
	var stone := Color("#9a948c")
	var timber := Color("#5b4636")
	var plaster := Color("#e6dccb")
	var inside := Color("#cdb08a")
	var west_in := Color("#6f8a6a")    # library and workshop: sage green
	var east_in := Color("#b47a52")    # dining room and kitchen: warm ochre
	var panel := Color("#7a5a40")
	# footing and floors (one floor for the whole house; the hall, wings and terrace)
	k.b(Vector3(56.0, 0.9, 25.0), Vector3(0, FL - 0.45, -2.0), K.STONE_DARK, false, true)
	k.b(Vector3(18.0, 0.05, 20.0), Vector3(0, FL - 0.02, 1.0), Color("#5e4030"), true)     # hall: dark boards
	k.b(Vector3(18.0, 0.05, 20.0), Vector3(-18.0, FL - 0.02, -2.0), Color("#6b4a36"), true)
	k.b(Vector3(18.0, 0.05, 20.0), Vector3(18.0, FL - 0.02, -2.0), Color("#6b4a36"), true)
	# hall checker in the middle
	for i in 6:
		for j in 6:
			if (i + j) % 2 == 0:
				k.b(Vector3(1.6, 0.02, 1.6), Vector3(-4.0 + float(i) * 1.6, FL + 0.01, -3.0 + float(j) * 1.6), Color("#d8cfc0"), true)
	# --- outer walls. Hall block x -9..9, z -9..11 (front door at z 11); wings x 9..27 / -27..-9, z -12..8.
	var hall_mid := Vector2(0, 1)
	var west_mid := Vector2(-18, -2)
	var east_mid := Vector2(18, -2)
	var win_lo := 1.2
	var win_hi := 4.0
	# hall front: the double door and two tall windows
	k.wall(Vector2(-9, 11), Vector2(9, 11), FL, HALL_H, 0.45, stone, [[7.4, 10.6, 0.0, 3.6], [2.5, 4.5, win_lo, win_hi], [13.5, 15.5, win_lo, win_hi], [2.5, 4.5, 5.6, 8.2], [7.8, 10.2, 5.2, 8.6], [13.5, 15.5, 5.6, 8.2]], inside, Callable(), hall_mid)
	# hall back: fireplace wall (the chimney goes up through it)
	k.wall(Vector2(9, -9), Vector2(-9, -9), FL, HALL_H, 0.45, stone, [[2.5, 4.5, 5.6, 8.2], [13.5, 15.5, 5.6, 8.2]], inside, Callable(), hall_mid)
	# hall sides above the wings (the wings' roofs meet them) and the open part in front of the wings
	for sx: float in [-1.0, 1.0]:
		var x := sx * 9.0
		k.wall(Vector2(x, 8), Vector2(x, 11), FL, HALL_H, 0.45, stone, [], inside, Callable(), hall_mid)
		k.wall(Vector2(x, -9), Vector2(x, 8), FL + CEIL, HALL_H - CEIL, 0.45, stone, [[6.0, 8.0, 0.6, 2.8], [11.0, 13.0, 0.6, 2.8]], inside, Callable(), hall_mid)
	# wings: outer walls (front z 8, back z -12, end x +-27)
	for sx: float in [-1.0, 1.0]:
		var mid := west_mid if sx < 0.0 else east_mid
		var wing_in := west_in if sx < 0.0 else east_in
		var x0 := sx * 9.0
		var x1 := sx * 27.0
		var front_holes: Array = [[2.0, 4.2, win_lo, win_hi], [7.0, 9.2, win_lo, win_hi], [12.0, 14.2, win_lo, win_hi]]
		var back_holes: Array = [[2.0, 4.2, win_lo, win_hi], [7.0, 9.2, win_lo, win_hi], [12.0, 14.2, win_lo, win_hi]]
		var end_holes: Array = [[3.0, 5.2, win_lo, win_hi], [13.0, 15.2, win_lo, win_hi]]
		if sx > 0.0:
			end_holes = [[3.6, 5.2, 0.0, 2.6], [11.0, 13.2, win_lo, win_hi], [15.0, 17.2, win_lo, win_hi]]   # the kitchen door (z -7)
		else:
			end_holes = [[2.6, 5.6, 0.0, 3.0], [11.0, 13.2, win_lo, win_hi], [15.0, 17.2, win_lo, win_hi]]   # the workshop's yard door
		k.wall(Vector2(x0, 8), Vector2(x1, 8), FL, CEIL, 0.4, stone, front_holes, wing_in, Callable(), mid)
		k.wall(Vector2(x1, -12), Vector2(x0, -12), FL, CEIL, 0.4, stone, back_holes, wing_in, Callable(), mid)
		k.wall(Vector2(x1, -12), Vector2(x1, 8), FL, CEIL, 0.4, stone, end_holes, wing_in, Callable(), mid)
		k.wall(Vector2(x0, -12), Vector2(x0, -9), FL, CEIL, 0.4, stone, [], wing_in, Callable(), mid)
		# upper storey: timber frame and plaster, set back a little, its windows lit
		var uy := FL + CEIL
		k.b(Vector3(18.4, 0.3, 20.4), Vector3(sx * 18.0, uy, -2.0), K.WOOD_DARK, false, true)
		for side: Array in [[Vector2(x0, 7.8), Vector2(x1, 7.8)], [Vector2(x1, -11.8), Vector2(x0, -11.8)], [Vector2(x1, -11.8), Vector2(x1, 7.8)]]:
			var a2: Vector2 = side[0]
			var c2: Vector2 = side[1]
			var ln := a2.distance_to(c2)
			var holes: Array = []
			var cnt := int(ln / 4.5)
			for wi in cnt:
				var u := (float(wi) + 0.5) * ln / float(cnt)
				holes.append([u - 0.7, u + 0.7, 0.8, 2.6])
			k.wall(a2, c2, uy + 0.15, 3.4, 0.3, plaster, holes, null, Callable(), mid)
			var dir := (c2 - a2) / ln
			var yaw := atan2(-dir.y, dir.x)
			for hl: Array in holes:
				var u := (float(hl[0]) + float(hl[1])) * 0.5
				var p2 := a2 + dir * u
				k.window(Vector3(p2.x, uy + 0.15 + 1.7, p2.y), yaw, 1.4, 1.8, 0.3, "lit" if (int(u) + int(sx)) % 3 != 0 else "dark", timber)
			# half-timbering: posts and a rail
			for ti in int(ln / 1.5) + 1:
				var p3 := a2 + dir * minf(ln, float(ti) * 1.5)
				k.box(Vector3(0.16, 3.4, 0.36), Transform3D(Basis(Vector3.UP, yaw), Vector3(p3.x, uy + 1.85, p3.y)), timber)
			k.box(Vector3(ln, 0.16, 0.36), Transform3D(Basis(Vector3.UP, yaw), Vector3((a2.x + c2.x) * 0.5, uy + 0.5, (a2.y + c2.y) * 0.5)), timber)
			k.box(Vector3(ln, 0.16, 0.36), Transform3D(Basis(Vector3.UP, yaw), Vector3((a2.x + c2.x) * 0.5, uy + 3.4, (a2.y + c2.y) * 0.5)), timber)
		# the wing's roof: steep slate, ridge along X, two chimneys
		k.roof(sx * 18.0, -2.0, 18.0, 20.0, uy + 3.5, 5.2, 0.8, K.SLATE)
		k.b(Vector3(1.4, 4.0, 1.4), Vector3(sx * 24.0, uy + 7.5, -6.0), stone, false, false)
		k.b(Vector3(1.6, 0.3, 1.6), Vector3(sx * 24.0, uy + 9.6, -6.0), K.STONE_DARK)
	# ground-floor windows: all warm (the house is lived in), the frames dark timber
	for sx: float in [-1.0, 1.0]:
		for u: float in [3.1, 8.1, 13.1]:
			k.window(Vector3(sx * (9.0 + u), FL + 2.6, 8.0), 0.0, 2.2, 2.8, 0.4, "lit", timber)
			k.window(Vector3(sx * (27.0 - u), FL + 2.6, -12.0), 0.0, 2.2, 2.8, 0.4, "lit" if u != 8.1 else "dark", timber)
		for u: float in ([12.1, 16.1] as Array):
			k.window(Vector3(sx * 27.0, FL + 2.6, -12.0 + u), PI * 0.5, 2.2, 2.8, 0.4, "lit", timber)
	for u: float in [3.5, 14.5]:
		k.window(Vector3(-9.0 + u, FL + 2.6, 11.0), 0.0, 2.0, 2.8, 0.45, "lit", timber)
		k.window(Vector3(-9.0 + u, FL + 6.9, 11.0), 0.0, 2.0, 2.6, 0.45, "lit", timber)
		k.window(Vector3(9.0 - u, FL + 6.9, -9.0), 0.0, 2.0, 2.6, 0.45, "dark", timber)
	k.window(Vector3(0, FL + 6.9, 11.0), 0.0, 2.4, 3.4, 0.45, "lit", timber)
	# the hall's roof: higher, ridge along Z (a gable to the front), a cupola with a gold star
	var hy := FL + HALL_H
	for side: float in [-1.0, 1.0]:
		var bas := Basis(Vector3(0, 0, 1), -side * atan2(5.0, 9.8))
		k.box(Vector3(sqrt(9.8 * 9.8 + 25.0), 0.2, 21.6), Transform3D(bas, Vector3(side * 4.9, hy + 2.5, 1.0)), K.SLATE, false, true)
		k.box(Vector3(sqrt(9.8 * 9.8 + 25.0), 0.02, 21.6), Transform3D(bas, Vector3(side * 4.9, hy + 2.38, 1.0)), panel, true)
	for gz: float in [11.0, -9.0]:
		for i in 8:
			var t := (float(i) + 0.5) / 8.0
			k.b(Vector3(18.0 * (1.0 - t), 5.0 / 8.0 + 0.01, 0.45), Vector3(0, hy + 5.0 * t, gz), stone if gz < 0.0 else plaster)
	k.b(Vector3(2.0, 2.2, 2.0), Vector3(0, hy + 5.6, 1.0), plaster)
	k.box(Vector3(2.4, 1.4, 2.4), Transform3D(Basis(Vector3.UP, PI / 4.0), Vector3(0, hy + 7.3, 1.0)), K.SLATE)
	k.lit(Vector3(0.12, 1.2, 0.12), Transform3D(Basis(Vector3(0, 0, 1), 0.0), Vector3(0, hy + 8.6, 1.0)), Color("#ffd27a"))
	for r in 5:
		k.lit(Vector3(0.9, 0.12, 0.12), Transform3D(Basis(Vector3(0, 0, 1), float(r) * TAU / 5.0), Vector3(0, hy + 9.3, 1.0)), Color("#ffd27a"))
	# the hall's chimney behind the fireplace
	k.b(Vector3(3.0, HALL_H + 7.0, 1.6), Vector3(0, FL + (HALL_H + 7.0) * 0.5, -9.9), stone, false, true)
	# the portico: four columns, a pediment, wide steps
	for cx: float in [-5.0, -2.2, 2.2, 5.0]:
		k.b(Vector3(0.75, 5.6, 0.75), Vector3(cx, FL + 2.8, 14.8), Color("#e9e2d4"), false, true)
		k.b(Vector3(1.0, 0.3, 1.0), Vector3(cx, FL + 5.7, 14.8), Color("#d8d0c0"))
	k.b(Vector3(12.4, 0.8, 4.6), Vector3(0, FL + 6.2, 13.0), Color("#e9e2d4"))
	for side: float in [-1.0, 1.0]:
		k.box(Vector3(6.9, 0.25, 5.0), Transform3D(Basis(Vector3(0, 0, 1), -side * 0.35), Vector3(side * 3.2, FL + 7.6, 13.0)), K.SLATE)
	k.b(Vector3(12.0, 0.5, 5.0), Vector3(0, FL - 0.25, 13.5), Color("#c9c2b4"), false, true)
	# the front door: two tall panelled leaves standing open into the hall
	for sx: float in [-1.0, 1.0]:
		k.box(Vector3(1.6, 3.5, 0.12), Transform3D(Basis(Vector3.UP, sx * 1.35), Vector3(sx * 1.5, FL + 1.75, 10.2)), Color("#3e2a1e"), true)
	K.light(n, Vector3(0, FL + 3.8, 12.0), Color("#ffc47a"), 1.4, 9.0)
	k.lit(Vector3(0.3, 0.45, 0.3), Transform3D(Basis.IDENTITY, Vector3(-2.2, FL + 3.4, 11.6)), K.WARM)
	k.lit(Vector3(0.3, 0.45, 0.3), Transform3D(Basis.IDENTITY, Vector3(2.2, FL + 3.4, 11.6)), K.WARM)
	_observatory(k, stone)
	k.commit(n, "Shell", 0.0)
	var lbl := K.sign_text(n, "STARFALL", Transform3D(Basis.IDENTITY, Vector3(0, FL + 6.25, 15.32)), 60, Color("#5b4636"))
	lbl.visibility_range_end = 90.0


## Wendell watches the sky: an octagonal stone turret at the back corner of the west wing with a copper dome
## and its slit open towards the north-east (towards Hollowbrook's tower).
static func _observatory(k: PlacesKit, stone: Color) -> void:
	var c := Vector3(-29.8, FL, -13.8)
	var R := 2.3
	var H := 13.0
	k.b(Vector3(R * 2.4, 1.0, R * 2.4), c + Vector3(0, 0.1, 0), K.STONE_DARK, false, true)   # a plinth, 0.6 m out of the ground
	for i in 8:
		var a := TAU * float(i) / 8.0
		var p := c + Vector3(cos(a) * R, H * 0.5, sin(a) * R)
		k.box(Vector3(R * 0.85, H, 0.5), Transform3D(Basis(Vector3.UP, -a + PI * 0.5), p), stone, false, true)
		if i % 2 == 0:
			k.window(c + Vector3(cos(a) * (R + 0.02), 8.5, sin(a) * (R + 0.02)), -a + PI * 0.5, 0.9, 1.6, 0.5, "lit", Color("#5b4636"))
	k.b(Vector3(R * 2.3, 0.4, R * 2.3), c + Vector3(0, H + 0.2, 0), K.STONE_DARK)
	for ring in 6:
		var t := float(ring) / 6.0
		var rr := R * cos(t * PI * 0.5) * 1.05
		var w2 := rr * 0.83 * 2.0
		for i in 8:
			if ring >= 1 and i == 1:
				continue   # the open slit
			var a := TAU * float(i) / 8.0 + PI / 8.0
			k.box(Vector3(w2 * 0.42, 0.62, 0.3), Transform3D(Basis(Vector3.UP, -a + PI * 0.5) * Basis(Vector3.RIGHT, -t * 1.2), c + Vector3(cos(a) * rr, H + 0.6 + sin(t * PI * 0.5) * R * 0.9, sin(a) * rr)), Color("#6f9a8a").darkened(t * 0.1))
	k.beam(c + Vector3(0, H + 1.2, 0), c + Vector3(1.6, H + 3.2, -1.2), 0.35, Color("#c8a85a"))


# ================================================================================ the rooms inside
static func _rooms(n: Node3D) -> void:
	var k := K.new()
	var inside := Color("#d9c7a6")
	var panel := Color("#7a5a40")
	# inner walls: hall to wings (doorways), library | workshop, dining | kitchen
	for sx: float in [-1.0, 1.0]:
		var x := sx * 9.0
		var wc := Color("#6f8a6a") if sx < 0.0 else Color("#b47a52")
		k.wall(Vector2(x, -9), Vector2(x, 8), FL, CEIL, 0.3, wc, [[9.0, 11.6, 0.0, 3.2], [2.0, 4.6, 0.0, 3.2]], Color("#cdb08a"), Callable(), Vector2(0, 0))
		k.wall(Vector2(sx * 9.2, -2), Vector2(sx * 26.8, -2), FL, CEIL, 0.3, wc, [[6.0, 8.6, 0.0, 3.0]], null)
		# paintings: a gold frame and a dark landscape, two per wing wall
		for pi2 in 2:
			var px := sx * (13.0 + float(pi2) * 9.0)
			for pz: float in [7.75, -11.75]:
				var fz := pz - signf(pz) * 0.04
				k.b(Vector3(1.6, 1.1, 0.06), Vector3(px, FL + 3.2, fz), Color("#c8a85a"), true)
				k.b(Vector3(1.36, 0.86, 0.02), Vector3(px, FL + 3.2, fz - signf(pz) * 0.04), [Color("#3b4a5a"), Color("#4a5a3b"), Color("#5a3b3b")][(pi2 + int(pz)) % 3], true)
		# ceilings of the wings
		k.b(Vector3(18.0, 0.12, 20.0), Vector3(sx * 18.0, FL + CEIL - 0.05, -2.0), Color("#efe4cf"), true)
		# wainscot panelling round the wing walls
		k.b(Vector3(17.6, 1.1, 0.04), Vector3(sx * 18.0, FL + 0.55, 7.78), panel, true)
		k.b(Vector3(17.6, 1.1, 0.04), Vector3(sx * 18.0, FL + 0.55, -11.78), panel, true)
	k.b(Vector3(17.6, 1.1, 0.04), Vector3(0, FL + 0.55, 10.76), panel, true)
	# --- the hall: the fireplace, the gallery, the grand stair (looks), the chandelier, the model town
	k.b(Vector3(4.6, 3.4, 1.0), Vector3(0, FL + 1.7, -8.3), Color("#b8ad9c"), true, true)
	k.b(Vector3(2.4, 1.8, 0.5), Vector3(0, FL + 0.9, -7.9), Color("#2b2522"), true)
	k.lit(Vector3(1.8, 0.5, 0.3), Transform3D(Basis.IDENTITY, Vector3(0, FL + 0.35, -7.75)), Color("#ff9a4a"))
	k.b(Vector3(5.0, 0.2, 1.2), Vector3(0, FL + 3.5, -8.2), Color("#a39684"), true)
	k.b(Vector3(1.9, 2.4, 0.08), Vector3(0, FL + 5.3, -8.62), Color("#c8a85a"), true)         # the portrait's frame
	k.b(Vector3(1.6, 2.1, 0.04), Vector3(0, FL + 5.3, -8.56), Color("#3b4a5a"), true)          # two boys under a star
	k.b(Vector3(0.5, 0.5, 0.03), Vector3(0, FL + 6.0, -8.53), Color("#f0d27a"), true)
	# the gallery round the hall at the upper floor
	k.b(Vector3(17.0, 0.3, 2.0), Vector3(0, FL + CEIL, -7.8), panel, true, true)
	for sx: float in [-1.0, 1.0]:
		k.b(Vector3(2.0, 0.3, 16.0), Vector3(sx * 7.8, FL + CEIL, 1.0), panel, true, true)
		for i in 12:
			k.b(Vector3(0.08, 0.9, 0.08), Vector3(sx * 6.9, FL + CEIL + 0.6, -6.5 + float(i) * 1.4), Color("#e3d6bd"), true)
		k.b(Vector3(0.12, 0.1, 16.0), Vector3(sx * 6.9, FL + CEIL + 1.05, 1.0), panel, true)
	# the grand stair: two flights up to the gallery from the back corners (a walkable ramp under the steps)
	for sx: float in [-1.0, 1.0]:
		for s in 18:
			k.b(Vector3(1.8, 0.31, 0.32), Vector3(sx * 7.6, FL + 0.155 + float(s) * 0.31, 6.5 - float(s) * 0.32), Color("#6b4a36"), true)
		var run := Vector3(sx * 7.6, FL + 2.8, 3.6)
		k.collider(Vector3(1.8, 0.2, 6.4), Transform3D(Basis(Vector3.RIGHT, atan2(5.58, 5.76)), run))
	# the chandelier
	var ch := Vector3(0, FL + HALL_H - 2.4, 1.0)
	k.b(Vector3(0.06, 2.2, 0.06), ch + Vector3(0, 1.3, 0), Color("#c8a85a"), true)
	for r in 8:
		var a := TAU * float(r) / 8.0
		k.b(Vector3(0.12, 0.3, 0.12), ch + Vector3(cos(a) * 1.4, 0.0, sin(a) * 1.4), Color("#c8a85a"), true)
		k.lit(Vector3(0.09, 0.22, 0.09), Transform3D(Basis.IDENTITY, ch + Vector3(cos(a) * 1.4, 0.26, sin(a) * 1.4)), Color("#ffe1a0"))
	k.box(Vector3(2.9, 0.1, 2.9), Transform3D(Basis(Vector3.UP, PI / 8.0), ch - Vector3(0, 0.12, 0)), Color("#c8a85a"), true)
	K.light(n, ch, Color("#ffd9a0"), 2.2, 16.0, true)
	# the model of Hollowbrook rebuilt in miniature: on a long table in the middle of the hall
	_model_town(k, Vector3(0, FL, 1.5))
	# rugs, two sofas by the fire
	PlacesExt.model_at(n, ART + "furn_rug_braided.glb", Transform3D(Basis.IDENTITY.scaled(Vector3(1.6, 1, 1.6)), Vector3(0, FL, -5.2)))
	PlacesExt.model_at(n, ART + "furn_sofa.glb", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-3.2, FL, -5.2)))
	PlacesExt.model_at(n, ART + "furn_sofa.glb", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(3.2, FL, -5.2)))
	PlacesExt.model_at(n, ART + "furn_christmas_tree.glb", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.6), Vector3(-6.5, FL, 8.5)))
	PlacesExt.model_at(n, ART + "furn_grandfather_clock.glb", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(8.5, FL, 9.6)))
	# the hall lived in: a piano by the fire, firs in tubs, a console table with a lamp, a rug under the model,
	# portraits between the doorways, sconces, curtains at the tall front windows
	var piano := Vector3(-5.6, FL, -8.35)
	k.b(Vector3(1.6, 1.25, 0.62), piano + Vector3(0, 0.62, 0), Color("#2b211c"), true, true)
	k.b(Vector3(1.5, 0.06, 0.24), piano + Vector3(0, 0.78, 0.38), Color("#f3efe6"), true)
	for kb in 7:
		k.b(Vector3(0.05, 0.05, 0.14), piano + Vector3(-0.6 + float(kb) * 0.2, 0.82, 0.34), Color("#1a1a1a"), true)
	k.b(Vector3(1.6, 0.08, 0.66), piano + Vector3(0, 1.28, 0), Color("#3a2a22"), true)
	k.b(Vector3(0.9, 0.08, 0.35), piano + Vector3(0, 0.5, 0.75), Color("#3a2a22"), true)
	k.b(Vector3(0.22, 0.3, 0.02), piano + Vector3(0.3, 1.1, 0.32), Color("#f6efdc"), true)
	for c in [Vector3(-8.2, FL, -8.2), Vector3(8.2, FL, -8.2), Vector3(-2.7, FL, 10.2), Vector3(2.7, FL, 10.2)]:
		PlacesExt.model_at(n, ART + "furn_potted_fir.glb", Transform3D(Basis.IDENTITY, c))
	k.b(Vector3(1.8, 0.85, 0.5), Vector3(5.2, FL + 0.42, 10.45), Color("#5b3e2c"), true, true)
	k.lit(Vector3(0.3, 0.35, 0.3), Transform3D(Basis.IDENTITY, Vector3(5.6, FL + 1.25, 10.45)), Color("#ffd9a0"))
	k.b(Vector3(0.08, 0.4, 0.08), Vector3(5.6, FL + 1.0, 10.45), Color("#c8a85a"), true)
	PlacesExt.model_at(n, ART + "furn_rug_patch.glb", Transform3D(Basis.IDENTITY.scaled(Vector3(3.6, 1, 3.0)), Vector3(0, FL, 1.5)))
	for sx: float in [-1.0, 1.0]:
		k.b(Vector3(0.06, 1.5, 1.2), Vector3(sx * 8.8, FL + 3.4, -2.2), Color("#c8a85a"), true)
		k.b(Vector3(0.03, 1.28, 0.98), Vector3(sx * 8.76, FL + 3.4, -2.2), Color("#4a3a5a") if sx < 0.0 else Color("#3b4a3a"), true)
		k.b(Vector3(0.02, 0.3, 0.24), Vector3(sx * 8.74, FL + 3.6, -2.2), Color("#e3c9a8"), true)
		for sz: float in [5.5, -6.0]:
			k.b(Vector3(0.12, 0.3, 0.12), Vector3(sx * 8.85, FL + 3.0, sz), Color("#c8a85a"), true)
			k.lit(Vector3(0.12, 0.2, 0.12), Transform3D(Basis.IDENTITY, Vector3(sx * 8.8, FL + 3.25, sz)), Color("#ffe1a0"))
	for u: float in [3.5, 14.5]:
		for side: float in [-1.0, 1.0]:
			k.b(Vector3(0.5, 3.2, 0.1), Vector3(-9.0 + u + side * 1.25, FL + 2.6, 10.68), Color("#7a2a2a"), true)
	# --- the library (west, front): shelves on every wall, armchairs, the gramophone, the lens under a cloth
	var shelves: Array = []
	for i in 7:
		shelves.append(Transform3D(Basis(Vector3.UP, PI), Vector3(-24.6 + float(i) * 2.1, FL, 7.55)))
	for i in 3:
		shelves.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-26.55, FL, 5.6 - float(i) * 2.1)))
	for i in 6:
		shelves.append(Transform3D(Basis.IDENTITY, Vector3(-25.2 + float(i) * 2.1, FL, -1.55)))
	PlacesExt.multi(n, ART + "furn_bookshelf.glb", shelves)
	PlacesExt.model_at(n, ART + "furn_rug_stripe.glb", Transform3D(Basis.IDENTITY.scaled(Vector3(2.4, 1, 2.4)), Vector3(-18.0, FL, 3.0)))
	PlacesExt.model_at(n, ART + "furn_armchair.glb", Transform3D(Basis(Vector3.UP, 0.6), Vector3(-20.5, FL, 1.5)))
	PlacesExt.model_at(n, ART + "furn_armchair.glb", Transform3D(Basis(Vector3.UP, -0.6), Vector3(-15.5, FL, 1.5)))
	PlacesExt.model_at(n, ART + "furn_coffee_table.glb", Transform3D(Basis.IDENTITY, Vector3(-18.0, FL, 3.0)))
	PlacesExt.model_at(n, ART + "furn_gramophone.glb", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-25.8, FL, 0.4)))
	PlacesExt.model_at(n, ART + "furn_floor_lamp.glb", Transform3D(Basis.IDENTITY, Vector3(-22.0, FL, 0.0)))
	# the globe on its stand
	k.b(Vector3(0.1, 0.9, 0.1), Vector3(-12.0, FL + 0.45, 5.5), Color("#c8a85a"), true)
	k.by(Vector3(0.75, 0.75, 0.75), Vector3(-12.0, FL + 1.25, 5.5), 0.4, Color("#5b7a8a"), true)
	# the lens on its stand under a cloth (the cloth is a node: gone in chapter 8, when the lens is crated)
	var ls := Vector3(-11.5, FL, 0.6)
	k.b(Vector3(0.9, 1.0, 0.9), ls + Vector3(0, 0.5, 0), Color("#4a3628"), true, true)
	lens_cloth = Node3D.new()
	lens_cloth.name = "LensCloth"
	lens_cloth.position = ls
	n.add_child(lens_cloth)
	var ck := K.new()
	ck.b(Vector3(1.2, 1.1, 0.6), Vector3(0, 1.55, 0), Color("#e9dcc0"), true)
	ck.b(Vector3(1.0, 0.4, 0.5), Vector3(0, 2.25, 0), Color("#efe4cf"), true)
	ck.by(Vector3(1.3, 0.6, 0.66), Vector3(0, 1.2, 0), 0.08, Color("#e2d3b4"), true)
	ck.commit(lens_cloth, "Cloth")
	Interactable.make(n, n.global_transform * (ls + Vector3(0, 1.0, 1.0)), 1.8, _cloth_prompt, _cloth_use, "LensLook")
	K.light(n, Vector3(-18.0, FL + 4.2, 3.0), Color("#ffd9a0"), 1.3, 12.0, true)
	# --- the workshop (west, back): benches, drawing boards with clockwork, the Star's model; Grandpa's place
	PlacesExt.model_at(n, ART + "furn_workbench.glb", Transform3D(Basis.IDENTITY, Vector3(-24.0, FL, -11.3)))
	PlacesExt.model_at(n, ART + "furn_workbench.glb", Transform3D(Basis.IDENTITY, Vector3(-20.5, FL, -11.3)))
	PlacesExt.model_at(n, ART + "furn_desk.glb", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-10.0, FL, -7.0)))
	PlacesExt.model_at(n, ART + "furn_map_board.glb", Transform3D(Basis.IDENTITY, Vector3(-15.0, FL, -11.78)))
	PlacesExt.model_at(n, ART + "story_clockwork.glb", Transform3D(Basis(Vector3.UP, 0.4).scaled(Vector3.ONE * 0.55), Vector3(-24.0, FL + 0.93, -11.3)))
	for i in 4:
		var dx := -17.5 + float(i) * 1.6
		k.b(Vector3(1.2, 0.9, 0.02), Vector3(dx, FL + 2.2, -11.76), Color("#e8eef4"), true)
		k.b(Vector3(0.7, 0.7, 0.01), Vector3(dx, FL + 2.2, -11.74), Color("#3b5a8a") if i % 2 == 0 else Color("#8a5a3b"), true)
	# a drafting table with the Star in pencil, a small brass model of the Star
	k.b(Vector3(1.8, 0.06, 1.1), Vector3(-15.0, FL + 1.05, -5.0), Color("#c8b48f"), true, true)
	k.b(Vector3(1.6, 0.01, 0.9), Vector3(-15.0, FL + 1.09, -5.0), Color("#eef2f6"), true)
	for c in 4:
		k.b(Vector3(0.08, 1.05, 0.08), Vector3(-15.8 + float(c % 2) * 1.6, FL + 0.52, -5.45 + float(c / 2) * 0.9), K.WOOD_DARK, true)
	for r in 5:
		k.lit(Vector3(0.36, 0.05, 0.05), Transform3D(Basis(Vector3.UP, float(r) * TAU / 5.0), Vector3(-14.4, FL + 1.3, -4.8)), Color("#e8c46a"))
	PlacesExt.model_at(n, ART + "furn_bookshelf.glb", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-26.55, FL, -4.5)))
	PlacesExt.model_at(n, ART + "furn_floor_lamp.glb", Transform3D(Basis.IDENTITY, Vector3(-12.5, FL, -10.6)))
	PlacesExt.model_at(n, ART + "furn_armchair.glb", Transform3D(Basis(Vector3.UP, 2.5), Vector3(-11.0, FL, -3.2)))
	for t2 in 2:
		var tx := -23.0 + float(t2) * 3.0
		k.b(Vector3(0.12, 0.8, 1.2), Vector3(tx - 0.9, FL + 0.4, -5.6), K.WOOD, true)
		k.b(Vector3(0.12, 0.8, 1.2), Vector3(tx + 0.9, FL + 0.4, -5.6), K.WOOD, true)
	# one great rib of the Star on the trestles, half riveted
	k.box(Vector3(5.6, 0.18, 0.3), Transform3D(Basis(Vector3(0, 0, 1), 0.12), Vector3(-21.5, FL + 0.95, -5.6)), Color("#7a6a52"), true)
	k.box(Vector3(4.2, 0.12, 0.24), Transform3D(Basis(Vector3(0, 0, 1), -0.35), Vector3(-21.0, FL + 1.2, -5.5)), Color("#9a7a42"), true)
	for g in 6:
		k.by(Vector3(0.5, 0.08, 0.5), Vector3(-25.6, FL + 0.95 + float(g) * 0.09, -9.0), float(g) * 0.4, Color("#b08d3a"), true)
	k.b(Vector3(1.0, 0.6, 0.7), Vector3(-25.6, FL + 0.3, -9.0), K.WOOD_OLD, true, true)
	K.light(n, Vector3(-18.0, FL + 4.2, -7.0), Color("#ffe2b0"), 1.4, 12.0, true)
	Interactable.make(n, n.global_transform * Vector3(-21.0, FL + 1.0, -8.0), 2.2, _lens_prompt, _lens_use, "LensCrate")
	# --- the dining room (east, front): a long table laid for guests, a sideboard, a tree
	for i in 3:
		PlacesExt.model_at(n, ART + "furn_table.glb", Transform3D(Basis.IDENTITY, Vector3(13.5 + float(i) * 1.62, FL, 3.0)))
	var chairs: Array = []
	for i in 6:
		chairs.append(Transform3D(Basis.IDENTITY, Vector3(13.1 + float(i) * 0.95, FL, 3.75)))
		chairs.append(Transform3D(Basis(Vector3.UP, PI), Vector3(13.1 + float(i) * 0.95, FL, 2.25)))
	PlacesExt.multi(n, ART + "furn_chair.glb", chairs)
	for i in 5:
		k.lit(Vector3(0.06, 0.25, 0.06), Transform3D(Basis.IDENTITY, Vector3(13.4 + float(i) * 1.0, FL + 0.93, 3.0)), Color("#ffe1a0"))
	PlacesExt.model_at(n, ART + "furn_christmas_tree.glb", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.2), Vector3(25.5, FL, 6.5)))
	PlacesExt.model_at(n, ART + "furn_wardrobe.glb", Transform3D(Basis(Vector3.UP, PI), Vector3(19.7, FL, 7.5)))
	PlacesExt.model_at(n, ART + "furn_wall_clock.glb", Transform3D(Basis.IDENTITY, Vector3(22.0, FL, -1.83)))
	# a fireplace on the dining room's end wall
	k.b(Vector3(0.9, 2.6, 1.6), Vector3(26.4, FL + 1.3, 2.1), Color("#b8ad9c"), true, true)
	k.b(Vector3(0.3, 1.0, 0.9), Vector3(26.0, FL + 0.5, 2.1), Color("#2b2522"), true)
	k.lit(Vector3(0.2, 0.35, 0.7), Transform3D(Basis.IDENTITY, Vector3(25.9, FL + 0.25, 2.1)), Color("#ff9a4a"))
	PlacesExt.model_at(n, ART + "furn_stockings.glb", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(25.95, FL, 2.1)))
	# the dining room laid for guests: plates and glasses, a candle chandelier, a sideboard with silver, two
	# armchairs by the fire, red curtains at the windows
	for i in 6:
		for side: float in [-1.0, 1.0]:
			var px := 13.1 + float(i) * 0.95
			var pz := 3.0 + side * 0.36
			k.b(Vector3(0.26, 0.02, 0.26), Vector3(px, FL + 0.775, pz), Color("#f4f1ea"), true)
			k.b(Vector3(0.06, 0.12, 0.06), Vector3(px + 0.2, FL + 0.83, pz - side * 0.1), Color("#cfe0ea"), true)
	var chand := Vector3(15.0, FL + 4.4, 3.0)
	k.b(Vector3(0.05, 1.1, 0.05), chand + Vector3(0, 0.6, 0), Color("#c8a85a"), true)
	k.b(Vector3(2.4, 0.08, 0.5), chand, Color("#c8a85a"), true)
	for c in 6:
		k.lit(Vector3(0.07, 0.2, 0.07), Transform3D(Basis.IDENTITY, chand + Vector3(-1.0 + float(c) * 0.4, 0.15, 0)), Color("#ffe1a0"))
	k.b(Vector3(2.6, 0.9, 0.55), Vector3(15.0, FL + 0.45, -1.55), Color("#4a3426"), true, true)
	k.b(Vector3(2.7, 0.05, 0.6), Vector3(15.0, FL + 0.92, -1.55), Color("#5b3e2c"), true)
	for j in 4:
		k.b(Vector3(0.14, 0.26 + float(j % 2) * 0.1, 0.14), Vector3(14.1 + float(j) * 0.6, FL + 1.08 + float(j % 2) * 0.05, -1.55), Color("#c9ced3"), true)
	k.b(Vector3(0.4, 0.12, 0.4), Vector3(16.3, FL + 1.0, -1.55), Color("#c94f3a"), true)
	PlacesExt.model_at(n, ART + "furn_armchair.glb", Transform3D(Basis(Vector3.UP, PI * 0.5 - 0.4), Vector3(24.2, FL, 0.6)))
	PlacesExt.model_at(n, ART + "furn_armchair.glb", Transform3D(Basis(Vector3.UP, PI * 0.5 + 0.4), Vector3(24.2, FL, 3.7)))
	for wx: float in [12.1, 17.1, 22.1]:
		for side: float in [-1.0, 1.0]:
			k.b(Vector3(0.45, 3.0, 0.1), Vector3(wx + side * 1.35, FL + 2.5, 7.68), Color("#7a2a2a"), true)
	PlacesExt.model_at(n, ART + "furn_rug_patch.glb", Transform3D(Basis.IDENTITY.scaled(Vector3(2.4, 1, 2.0)), Vector3(15.0, FL, 3.0)))
	K.light(n, Vector3(15.0, FL + 4.2, 3.0), Color("#ffd9a0"), 1.2, 12.0, true)
	# --- the kitchen (east, back): the range, the sink, the pantry, a big scrubbed table
	PlacesExt.model_at(n, ART + "furn_cook_stove.glb", Transform3D(Basis.IDENTITY, Vector3(19.0, FL, -11.3)))
	PlacesExt.model_at(n, ART + "furn_counter_sink.glb", Transform3D(Basis.IDENTITY, Vector3(22.0, FL, -11.4)))
	PlacesExt.model_at(n, ART + "furn_pantry_shelf.glb", Transform3D(Basis.IDENTITY, Vector3(15.5, FL, -11.5)))
	PlacesExt.model_at(n, ART + "furn_cold_box.glb", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(26.4, FL, -10.6)))
	PlacesExt.model_at(n, ART + "furn_table.glb", Transform3D(Basis.IDENTITY, Vector3(18.5, FL, -6.0)))
	k.b(Vector3(0.4, 0.3, 0.4), Vector3(18.5, FL + 0.92, -6.0), Color("#c9a26a"), true)     # a pie, of course
	K.light(n, Vector3(19.0, FL + 4.2, -7.0), Color("#ffe2b0"), 1.3, 12.0, true)
	k.commit(n, "Rooms", 0.0)
	# Mrs. Finch's kitchen door: hand over the Goldpine crate (when it was brought without the items seat)
	Interactable.make(n, n.global_transform * Vector3(28.2, FL + 1.0, -7.0), 2.6, _finch_prompt, _finch_use, "KitchenDoor")


## The miniature town: a loop of street, tiny houses, the mill, the square, and the clock tower with its star.
static func _model_town(k: PlacesKit, at: Vector3) -> void:
	k.b(Vector3(5.6, 0.85, 2.8), at + Vector3(0, 0.42, 0), Color("#4a3628"), true, true)
	k.b(Vector3(5.4, 0.04, 2.6), at + Vector3(0, 0.87, 0), Color("#e8eef2"), true)
	var t := at + Vector3(0, 0.89, 0)
	for i in 22:
		var a := TAU * float(i) / 22.0
		var p := t + Vector3(cos(a) * 2.2, 0, sin(a) * 0.95)
		k.box(Vector3(0.22, 0.2 + 0.08 * float(i % 3), 0.18), Transform3D(Basis(Vector3.UP, -a), p + Vector3(0, 0.12, 0)), [Color("#c8695a"), Color("#e3d6bd"), Color("#7a9ab0"), Color("#d8b25a")][i % 4], true)
		k.box(Vector3(0.24, 0.06, 0.2), Transform3D(Basis(Vector3.UP, -a), p + Vector3(0, 0.26 + 0.08 * float(i % 3), 0)), Color("#4f5560"), true)
	for i in 30:
		var a := TAU * float(i) / 30.0
		k.box(Vector3(0.48, 0.01, 0.1), Transform3D(Basis(Vector3.UP, -a + PI * 0.5), t + Vector3(cos(a) * 1.75, 0.005, sin(a) * 0.75)), Color("#8d8a86"), true)
	k.b(Vector3(0.6, 0.3, 0.4), t + Vector3(0.6, 0.15, -0.2), Color("#9a948c"), true)          # the mill
	k.b(Vector3(0.5, 0.02, 0.45), t + Vector3(-0.4, 0.01, 0.1), Color("#b8b0a4"), true)       # the square
	k.b(Vector3(0.18, 0.9, 0.18), t + Vector3(2.35, 0.45, 0.05), Color("#a99a83"), true)     # the clock tower
	k.lit(Vector3(0.16, 0.16, 0.04), Transform3D(Basis(Vector3(0, 0, 1), PI / 4.0), t + Vector3(2.35, 1.0, 0.05)), Color("#ffd27a"))
	k.lit(Vector3(0.16, 0.16, 0.04), Transform3D(Basis.IDENTITY, t + Vector3(2.35, 1.0, 0.05)), Color("#ffd27a"))


static func _cloth_prompt(_p: Node) -> String:
	if PlacesExt.lens_out or not is_instance_valid(lens_cloth) or not lens_cloth.visible:
		return ""
	return "E: Lift a corner of the cloth"


static func _cloth_use(_p: Node) -> void:
	Events.toast.emit("Under the cloth: a great lens of cut glass, as big as a cartwheel. It catches the fire's light.")


static func _lens_prompt(_p: Node) -> String:
	if PlacesExt.lens_out or not StoryExt.open("hide_road_gate"):
		return ""
	return "E: Pack the Star's lens in its padded crate"


static func _lens_use(_p: Node) -> void:
	Game.request("places_lens", [])


static func handle_lens(peer: int) -> bool:
	if PlacesExt.lens_out or not StoryExt.open("hide_road_gate"):
		return true
	var node := Game._player_node(peer)
	if node == null or node.global_position.distance_to(lens_spot) > 6.0 + (PlacesExt.LAG if peer != Net.my_id() else 0.5):
		return true
	PlacesExt.lens_out = true
	if ItemsExt.ON and ItemsDefs.known("star_lens"):
		ItemsExt.spawn("star_lens", 1, lens_spot)
		Game._toast_to(peer, "The lens is crated. It is heavy: two can carry it, or drag it to a car.")
	else:
		PlacesExt.home["lens"] = true
		StoryExt.note("delivered", "lens", 1, peer)
	Game.ext_sync("places")
	PlacesExt._show(true)
	return true


static func _finch_prompt(_p: Node) -> String:
	if PlacesExt.crate_given:
		return ""
	if not _story_wants("delivered", "winter_table"):
		return ""
	return "E: Hand the Goldpine crate to Mrs. Finch" if _crate_here() else "Mrs. Finch is waiting for the Goldpine crate from the plane."


static func _finch_use(_p: Node) -> void:
	Game.request("places_finch", [])


static func _crate_here() -> bool:
	return not ItemsExt.ON or not ItemsDefs.known("goldpine_crate") or ItemsExt.count_near(kitchen_door, "goldpine_crate", 7.0) > 0


static func handle_finch(peer: int) -> bool:
	if PlacesExt.crate_given or not _story_wants("delivered", "winter_table"):
		return true
	var node := Game._player_node(peer)
	if node == null or node.global_position.distance_to(kitchen_door) > 6.0 + (PlacesExt.LAG if peer != Net.my_id() else 0.5):
		return true
	if not _crate_here():
		return true
	if ItemsExt.ON and ItemsDefs.known("goldpine_crate"):
		ItemsExt.consume_near(kitchen_door, "goldpine_crate", 1, 7.0)
	PlacesExt.crate_given = true
	StoryExt.note("delivered", "winter_table", 1, peer)
	Game.ext_sync("places")
	PlacesExt._show(true)
	return true


static func _story_wants(kind: String, tag: String) -> bool:
	return PlacesExt.story_wants(kind, tag)


# ================================================================================ the forecourt
static func _forecourt(n: Node3D) -> void:
	var k := K.new()
	# gravel sweep from the steps to the turning circle, a frozen fountain, clipped yews, lamp posts
	for i in 6:
		var z := 18.0 + float(i) * 3.0
		var y := _ly(0.0, z)
		k.b(Vector3(9.0, 0.06, 3.1), Vector3(0, y + 0.03, z), Color("#b7ada0"))
	var fy := _ly(0.0, 30.0)
	k.b(Vector3(6.0, 0.7, 6.0), Vector3(-12.0, _ly(-12.0, 24.0) + 0.35, 24.0), K.STONE)
	k.b(Vector3(5.2, 0.08, 5.2), Vector3(-12.0, _ly(-12.0, 24.0) + 0.66, 24.0), Color("#cfe3ef"))
	k.b(Vector3(0.7, 2.2, 0.7), Vector3(-12.0, _ly(-12.0, 24.0) + 1.5, 24.0), Color("#c9c2b4"))
	k.b(Vector3(1.6, 0.25, 1.6), Vector3(-12.0, _ly(-12.0, 24.0) + 2.6, 24.0), Color("#c9c2b4"))
	for sx: float in [-1.0, 1.0]:
		for i in 4:
			var z := 18.5 + float(i) * 3.4
			var p := Vector3(sx * 6.0, _ly(sx * 6.0, z), z)
			for li in 5:
				var lw := 1.3 - float(li) * 0.24
				k.by(Vector3(lw, 0.5, lw), p + Vector3(0, 0.25 + float(li) * 0.42, 0), 0.4 * float(li), Color("#2f4a36").lightened(float(li) * 0.03))
			k.b(Vector3(0.5, 0.1, 0.5), p + Vector3(0, 2.2, 0), K.SNOW)
		# the gate pillars at the end of the forecourt (gates standing open), gold stars on top
		var gp := Vector3(sx * 6.5, _ly(sx * 6.5, 27.0), 27.0)
		k.b(Vector3(1.0, 3.2, 1.0), gp + Vector3(0, 1.6, 0), K.STONE, false, true)
		k.b(Vector3(1.2, 0.25, 1.2), gp + Vector3(0, 3.3, 0), K.STONE_DARK)
		for r in 5:
			k.lit(Vector3(0.55, 0.1, 0.1), Transform3D(Basis(Vector3(0, 0, 1), float(r) * TAU / 5.0), gp + Vector3(0, 3.9, 0)), Color("#e8c46a"))
		k.box(Vector3(3.6, 2.4, 0.08), Transform3D(Basis(Vector3.UP, sx * 1.4), gp + Vector3(-sx * 0.4, 1.3, -1.8)), K.IRON)
		# lamps along the sweep
		for i in 2:
			var lz := 19.0 + float(i) * 6.0
			var lp := Vector3(sx * 4.8, _ly(sx * 4.8, lz), lz)
			k.b(Vector3(0.14, 3.0, 0.14), lp + Vector3(0, 1.5, 0), K.IRON)
			k.lit(Vector3(0.3, 0.4, 0.3), Transform3D(Basis.IDENTITY, lp + Vector3(0, 3.2, 0)), K.WARM)
	k.commit(n, "Forecourt", 0.0)
	K.light(n, Vector3(0, fy + 3.5, 22.0), Color("#ffc47a"), 1.2, 14.0)
	# the kitchen yard and the workshop yard: gravel, crates, a bench
	var k2 := K.new()
	var ky := _ly(31.0, -7.0)
	k2.b(Vector3(7.0, 0.06, 8.0), Vector3(31.0, ky + 0.03, -7.0), Color("#b7ada0"))
	k2.b(Vector3(0.9, 0.7, 0.7), Vector3(30.0, ky + 0.35, -10.0), K.WOOD)
	k2.b(Vector3(0.8, 0.6, 0.6), Vector3(30.1, ky + 1.0, -10.0), K.WOOD_OLD)
	k2.lit(Vector3(0.25, 0.35, 0.25), Transform3D(Basis.IDENTITY, Vector3(27.5, FL + 2.8, -5.6)), K.WARM)
	var wy := _ly(-31.0, -5.0)
	k2.b(Vector3(7.0, 0.06, 10.0), Vector3(-31.0, wy + 0.03, -5.0), Color("#b7ada0"))
	k2.commit(n, "Yards", 0.0)


## Ground height in the house's frame.
static func _ly(x: float, z: float) -> float:
	var w := xf * Vector3(x, 0, z)
	return (xf.affine_inverse() * Vector3(w.x, MapPlan.height(w.x, w.z), w.z)).y


# ================================================================================ the hidden lane's gate
## After the bend, unseen from the ring: a plain timber gate between two stone walls running into the trees.
## Shut for cars until chapter 7 is done (StoryExt.open("hide_road_gate")); a walker's gap stays at the side.
static func _lane_gate() -> void:
	var g := MapPlan.feature("hide_road_gate")
	var pts: Array = g.get("pts", [[1832.0, -600.0]])
	var gp := Vector2(float(pts[0][0]), float(pts[0][1]))
	var dir := Vector2(1, 0)
	for e: Dictionary in MapPlan.edges():
		if String(e.get("name", "")) != "(unsigned lane)":
			continue
		var ep: Array = e.get("pts", [])
		var best := 1e9
		for i in ep.size() - 1:
			var a := Vector2(float(ep[i][0]), float(ep[i][1]))
			var c := Vector2(float(ep[i + 1][0]), float(ep[i + 1][1]))
			var q := Geometry2D.get_closest_point_to_segment(gp, a, c)
			if q.distance_to(gp) < best:
				best = q.distance_to(gp)
				dir = (c - a).normalized()
	var y := MapPlan.surface_height(gp.x, gp.y)
	var gn := Node3D.new()
	gn.name = "LaneGate"
	root.add_child(gn)
	# frame: +Z along the lane (towards the house), +X across it
	var bas := Basis(Vector3.UP, atan2(dir.x, dir.y))
	gn.transform = Transform3D(bas, Vector3(gp.x, y, gp.y))
	var k := K.new()
	var hw := 3.4
	for sx: float in [-1.0, 1.0]:
		k.b(Vector3(0.5, 2.2, 0.5), Vector3(sx * (hw + 0.25), 1.0, 0), K.WOOD_DARK, false, true)
		# dry-stone walls running off into the trees
		for i in 8:
			var x := sx * (hw + 1.0 + float(i) * 3.0)
			var wy := MapPlan.height((gn.transform * Vector3(x, 0, 0)).x, (gn.transform * Vector3(x, 0, 0)).z) - y
			k.b(Vector3(3.05, 1.3, 0.8), Vector3(x, wy + 0.5, 0), K.STONE_DARK, false, true)
			k.b(Vector3(3.0, 0.2, 0.7), Vector3(x, wy + 1.2, 0), K.SNOW)
	k.b(Vector3(0.9, 0.5, 0.05), Vector3(-hw - 0.25, 1.6, 0.27), Color("#d6cdb8"))
	k.commit(gn, "LaneGatePosts", 0.0)
	K.sign_text(gn, "PRIVATE", Transform3D(Basis(Vector3.UP, PI), Vector3(-hw - 0.25, 1.6, -0.28)), 32, Color("#3a2f28"))
	K.sign_text(gn, "PRIVATE", Transform3D(Basis.IDENTITY, Vector3(-hw - 0.25, 1.6, 0.3)), 32, Color("#3a2f28"))
	lane_body = StaticBody3D.new()
	gn.add_child(lane_body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(hw * 2.0, 2.2, 0.3)
	cs.shape = bs
	cs.position = Vector3(0, 1.1, 0)
	lane_body.add_child(cs)
	for sx: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = Vector3(sx * hw, 0, 0)
		gn.add_child(hinge)
		var lk := K.new()
		var mid := -sx * hw * 0.5
		for r in 4:
			lk.b(Vector3(hw - 0.1, 0.14, 0.07), Vector3(mid, 0.4 + float(r) * 0.42, 0), K.WOOD_OLD)
		lk.box(Vector3(0.1, sqrt(hw * hw + 1.6), 0.07), Transform3D(Basis(Vector3(0, 0, 1), sx * atan2(hw, 1.26)), Vector3(mid, 1.03, 0.02)), K.WOOD)
		lk.commit(hinge, "Leaf")
		lane_leaves.append([hinge, 0.0, sx * deg_to_rad(95.0)])
	Interactable.make(gn, gn.transform * Vector3(0, 1.0, -1.5), 3.0, _lane_prompt, _lane_use, "LaneGateUse")
	K.mark_road_gate(gn)
	# past the gate the lane is suddenly cared for: warm lanterns on iron posts all the way to the house
	var lk2 := K.new()
	for e: Dictionary in MapPlan.edges():
		if String(e.get("name", "")) != "(unsigned lane)":
			continue
		var ep: Array = e.get("pts", [])
		var acc := 0.0
		var next := 8.0
		var past := false
		for i in ep.size() - 1:
			var a := Vector2(float(ep[i][0]), float(ep[i][1]))
			var c := Vector2(float(ep[i + 1][0]), float(ep[i + 1][1]))
			if not past and a.distance_to(gp) < 2.0:
				past = true
			if not past:
				continue
			var sl := a.distance_to(c)
			var d2 := (c - a) / maxf(sl, 0.01)
			while next < acc + sl:
				var side := 1.0 if int(next / 14.0) % 2 == 0 else -1.0
				var q := a + d2 * (next - acc) + Vector2(-d2.y, d2.x) * 4.2 * side
				var qy := MapPlan.height(q.x, q.y)
				lk2.b(Vector3(0.12, 2.6, 0.12), Vector3(q.x, qy + 1.3, q.y), K.IRON)
				lk2.b(Vector3(0.36, 0.08, 0.36), Vector3(q.x, qy + 2.62, q.y), K.IRON)
				lk2.lit(Vector3(0.26, 0.34, 0.26), Transform3D(Basis.IDENTITY, Vector3(q.x, qy + 2.82, q.y)), K.WARM)
				next += 14.0
			acc += sl
	lk2.commit(root, "LaneLanterns", 300.0)


static func _lane_prompt(_p: Node) -> String:
	if StoryExt.open("hide_road_gate"):
		return ""
	return "The gate is chained. A note: \"Deliveries by air. W.G.\""


static func _lane_use(_p: Node) -> void:
	Events.toast.emit("Chained shut. Whoever lives up this lane does not want cars.")


# ================================================================================ the hidden strip
static func _strip() -> void:
	var f := MapPlan.feature("sf_strip")
	var pts: Array = f.get("pts", [[1937.0, -550.0], [1937.0, -320.0]])
	var w := float(f.get("w", 22.0))
	var a := Vector2(float(pts[0][0]), float(pts[0][1]))
	var c := Vector2(float(pts[1][0]), float(pts[1][1]))
	var ln := a.distance_to(c)
	var dir := (c - a) / ln
	var mid := (a + c) * 0.5
	var y := MapPlan.height(mid.x, mid.y)
	var sn := Node3D.new()
	sn.name = "Strip"
	root.add_child(sn)
	var bas := Basis(Vector3.UP, atan2(dir.x, dir.y))   # +Z along the strip
	sn.transform = Transform3D(bas, Vector3(mid.x, y, mid.y))
	var k := K.new()
	k.b(Vector3(w - 4.0, 0.05, ln), Vector3(0, 0.025, 0), Color("#9aa6b0"), true)   # packed and swept: no fresh snow on it
	for tx: float in [-2.2, 2.2]:
		k.b(Vector3(0.5, 0.02, ln - 10.0), Vector3(tx, 0.06, 0), Color("#7f8b95"), true)
	for i in int(ln / 20.0) + 1:
		var z := -ln * 0.5 + float(i) * 20.0
		for sx: float in [-1.0, 1.0]:
			k.b(Vector3(0.5, 0.8, 0.5), Vector3(sx * (w * 0.5 - 1.5), 0.4, z), Color("#e0683a"))
			k.b(Vector3(0.5, 0.12, 0.5), Vector3(sx * (w * 0.5 - 1.5), 0.86, z), K.SNOW)
	for zz: float in [-ln * 0.5 + 6.0, ln * 0.5 - 6.0]:
		for i in 6:
			k.b(Vector3(1.2, 0.03, 8.0), Vector3(-6.0 + float(i) * 2.4, 0.06, zz), Color("#f2f4f6"), true)
	# windsock and a little shed at the north end; a bench; the path up to the house starts here
	var nz := -ln * 0.5 - 6.0
	k.b(Vector3(0.12, 6.0, 0.12), Vector3(w * 0.5 + 3.0, 3.0, nz + 10.0), Color("#e8e2d2"))
	k.box(Vector3(0.6, 0.6, 2.0), Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3(w * 0.5 + 3.0, 5.6, nz + 11.0)), Color("#e0683a"))
	k.b(Vector3(5.0, 3.0, 4.0), Vector3(-w * 0.5 - 4.0, 1.5, nz + 6.0), Color("#7a6858"), false, true)
	k.box(Vector3(5.6, 0.2, 4.8), Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(-w * 0.5 - 4.0, 3.2, nz + 6.0)), K.SLATE)
	k.commit(sn, "Strip", 0.0)
	K.sign_text(sn, "STARFALL", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-w * 0.5 - 1.48, 2.2, nz + 6.0)), 50, Color("#efe6cf"))
	strip_park = sn.transform * Vector3(0, 0.2, -ln * 0.5 + 12.0)
	# the path from the strip's north end to the kitchen yard: gravel and a lamp every 18 m
	var from := sn.transform * Vector3(0, 0, -ln * 0.5 - 2.0)
	var to := xf * Vector3(32.0, 0, -4.0)
	var pk := K.new()
	var d2 := Vector2(to.x - from.x, to.z - from.z)
	var pl := d2.length()
	var pdir := d2 / pl
	var steps := int(pl / 3.0)
	for i in steps:
		var t := (float(i) + 0.5) / float(steps)
		var p := Vector2(from.x, from.z) + d2 * t
		var py := MapPlan.height(p.x, p.y)
		pk.box(Vector3(2.4, 0.06, 3.1), Transform3D(Basis(Vector3.UP, atan2(pdir.x, pdir.y)), Vector3(p.x, py + 0.04, p.y)), Color("#b7ada0"))
		if i % 6 == 3:
			var lp := p + Vector2(-pdir.y, pdir.x) * 2.0
			var ly := MapPlan.height(lp.x, lp.y)
			pk.b(Vector3(0.12, 2.6, 0.12), Vector3(lp.x, ly + 1.3, lp.y), K.IRON)
			pk.lit(Vector3(0.26, 0.34, 0.26), Transform3D(Basis.IDENTITY, Vector3(lp.x, ly + 2.75, lp.y)), K.WARM)
	pk.commit(root, "StripPath", 0.0)
	# the strip watches for a plane come to rest (host): see tick()
	strip_area = Area3D.new()
	strip_area.name = "StripArea"
	strip_area.collision_layer = 0
	strip_area.collision_mask = 0xFFFF
	strip_area.monitorable = false
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w + 6.0, 8.0, ln + 20.0)
	cs.shape = bs
	cs.position = Vector3(0, 3.0, 0)
	strip_area.add_child(cs)
	sn.add_child(strip_area)


static func _is_plane(b: Node) -> bool:
	if b == null:
		return false
	if b.is_in_group("planes") or b.is_in_group("aircraft") or b.is_in_group("plane"):
		return true
	var s: Variant = b.get_script()
	return s is Script and String((s as Script).resource_path).contains("planes/plane")


## Host, every 3 s: a plane resting on the strip, the Goldpine crate brought to the kitchen door.
static func tick() -> bool:
	var changed := false
	# the planes seat tells the story about the landing; this seat unloads the Goldpine crate beside the plane
	# once the story wants it at the kitchen door (once per game: crate_out is saved)
	var crate_ok := ItemsExt.ON and ItemsDefs.known("goldpine_crate")
	if crate_ok and not PlacesExt.crate_out and not PlacesExt.crate_given and is_instance_valid(strip_area) and _story_wants("delivered", "winter_table"):
		for b: Node3D in strip_area.get_overlapping_bodies():
			if not _is_plane(b):
				continue
			var v: Variant = b.get("linear_velocity")
			if v is Vector3 and (v as Vector3).length() > 4.0:
				continue
			PlacesExt.crate_out = true
			ItemsExt.spawn("goldpine_crate", 1, b.global_position + b.global_transform.basis.x * 3.0)
			Game._announce("The Goldpine crate is out of the plane. Mrs. Finch waits at the kitchen door, up the lit path.")
			changed = true
			break
	if not PlacesExt.crate_given and ItemsExt.ON and ItemsDefs.known("goldpine_crate") and _story_wants("delivered", "winter_table"):
		if ItemsExt.count_near(kitchen_door, "goldpine_crate", 7.0) > 0:
			ItemsExt.consume_near(kitchen_door, "goldpine_crate", 1, 7.0)
			PlacesExt.crate_given = true
			StoryExt.note("delivered", "winter_table")
			Game._announce("Mrs. Finch took the Goldpine crate in. \"Do come through to the hall.\"")
			changed = true
	return changed


## Every PC: the lane gate follows the story, the cloth leaves when the lens is crated.
static func show(animate: bool) -> void:
	var open := StoryExt.open("hide_road_gate")
	for lv: Array in lane_leaves:
		var h: Node3D = lv[0]
		if not is_instance_valid(h):
			continue
		var want: float = lv[2] if open else lv[1]
		if animate and h.is_inside_tree() and absf(h.rotation.y - want) > 0.01:
			h.create_tween().tween_property(h, "rotation:y", want, 2.0)
		else:
			h.rotation.y = want
	if is_instance_valid(lane_body):
		(lane_body.get_child(0) as CollisionShape3D).disabled = open
	if is_instance_valid(lens_cloth):
		lens_cloth.visible = not PlacesExt.lens_out
