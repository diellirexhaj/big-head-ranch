class_name CityProps
extends RefCounted
## New Evergreen (city seat): the small things that make a street - traffic lights, hydrants, bins, benches,
## bus stop, subway-style stairs, cocoa cart, cafe terraces, parked cars and a few townspeople.

const CAR_KIT := "res://assets/models/kenney/car-kit/"
const BENCH := "res://assets/models/props/bench_cartoon.glb"
const CARS: Array[String] = ["sedan", "taxi", "suv", "hatchback-sports", "sedan-sports", "delivery", "suv-luxury", "taxi"]


static func build(city: Node3D, trim: SurfaceTool, body: SurfaceTool, glow: SurfaceTool) -> void:
	# (the painted signal heads are gone: town traffic has working lights at these crossings, scripts/traffic_lights.gd)
	_kerb_things(city, trim, body)
	_bus_stop(city, trim, body, glow)
	_subway(city, trim, body, glow)
	_cart(city, trim, body, glow)
	_terraces(city, trim, body, glow)
	_cars(city)
	_people(city)
	for row: Array in seats():
		CitySeat.add(city, row[0], row[1])


## Chairs and benches players can sit on: rows [Vector3 seat position, yaw the sitter faces].
static func seats() -> Array:
	var out: Array = []
	for b: Vector3 in bench_spots():
		for off: float in [-0.42, 0.42]:
			out.append([Vector3(b.x, CityPlan.SLAB_Y + 0.5, b.y) + Basis(Vector3.UP, b.z) * Vector3(off, 0, 0), b.z])
	for t: Dictionary in terrace_tables():
		for ch: Vector3 in t["chairs"]:
			out.append([Vector3(ch.x, CityPlan.SLAB_Y + 0.48, ch.y), ch.z])
	return out


static func _traffic_lights(trim: SurfaceTool, glow: SurfaceTool) -> void:
	var iron := CityBuild.lin("#2a2d33")
	var hw := CityPlan.AVE_W * 0.5
	var xs: Array[Vector2] = [Vector2(205, 4), Vector2(250, 4), Vector2(295, 5), Vector2(340, 4)]
	for v: Vector2 in xs:
		# two posts per crossing, diagonal corners; the head hangs over the avenue
		for s: float in [-1.0, 1.0]:
			var px := v.x + s * (v.y + 0.6)
			var pz := CityPlan.AVE_Z - s * (hw + 0.6)
			if s < 0.0 and v.x > 277.0 and v.x < 313.0:
				pz = CityPlan.AVE_Z - s * (hw + 0.6)
			var xf := Transform3D(Basis(Vector3.UP, 0.0 if s > 0.0 else PI), Vector3(px, CityPlan.SLAB_Y, pz))
			Props.vc_box(trim, Vector3(0.18, 5.6, 0.18), xf * CityBuild.T(0, 2.8, 0), iron)
			Props.vc_box(trim, Vector3(0.12, 0.12, 4.2), xf * CityBuild.T(0, 5.5, 2.1), iron)
			for head: Vector3 in [Vector3(0, 4.95, 4.0), Vector3(0, 3.0, 0.22)]:
				var hx := xf * Transform3D(Basis(Vector3.UP, -PI * 0.5 * s), head)
				Props.vc_box(trim, Vector3(0.42, 1.1, 0.3), hx, CityBuild.lin("#d9a21f"))
				var cols: Array[String] = ["#ff3b30", "#ffb020", "#2fdf6a"]
				var on := 2 if head.y > 4.0 else 0
				for i in 3:
					var c := Color(cols[i])
					if i == on:
						c.a = 0.5
						Props.vc_box(glow, Vector3(0.22, 0.22, 0.06), hx * CityBuild.T(0, 0.33 - 0.33 * float(i), 0.16), c)
					else:
						Props.vc_box(trim, Vector3(0.22, 0.22, 0.04), hx * CityBuild.T(0, 0.33 - 0.33 * float(i), 0.16), c.srgb_to_linear().darkened(0.75))


static func bench_spots() -> Array[Vector3]:
	# Vector3(x, z, yaw the sitter faces)
	var out: Array[Vector3] = []
	for x: float in [188.0, 228.0, 268.0, 318.0]:
		out.append(Vector3(x, CityPlan.N_Z1 - 1.0, 0.0))
	for x: float in [190.0, 222.0, 262.0, 324.0]:
		out.append(Vector3(x, CityPlan.S_Z0 + 1.0, PI))
	# plaza: a ring of benches looking at the tree
	var c := CityPlan.TREE_POS
	for i in 6:
		var a := TAU * (float(i) + 0.5) / 6.0
		var p := c + Vector2(cos(a), sin(a)) * 6.4
		out.append(Vector3(p.x, p.y, atan2(c.x - p.x, c.y - p.y)))
	return out


static func _kerb_things(city: Node3D, trim: SurfaceTool, body: SurfaceTool) -> void:
	var red := CityBuild.lin("#c2261f")
	var green := CityBuild.lin("#1f4a36")
	var k := 0
	for x: float in [184.0, 216.0, 240.0, 262.0, 284.0, 308.0, 330.0, 350.0]:
		var z := CityPlan.N_Z1 - 0.6 if k % 2 == 0 else CityPlan.S_Z0 + 0.6
		if k % 2 == 1 and x > 277.0 and x < 313.0:
			z = CityPlan.N_Z1 - 0.6
		# hydrant
		var y := CityPlan.SLAB_Y
		Props.vc_box(trim, Vector3(0.26, 0.6, 0.26), CityBuild.T(x, y + 0.3, z), red)
		Props.vc_box(trim, Vector3(0.34, 0.1, 0.34), CityBuild.T(x, y + 0.62, z), red)
		Props.vc_box(trim, Vector3(0.5, 0.14, 0.14), CityBuild.T(x, y + 0.4, z), red)
		Props.vc_box(body, Vector3(0.2, 0.12, 0.2), CityBuild.T(x, y + 0.72, z), red)
		# litter bin a few steps on
		var bx := x + 3.4
		Props.vc_box(body, Vector3(0.55, 0.9, 0.55), CityBuild.T(bx, y + 0.45, z), green)
		Props.vc_box(trim, Vector3(0.62, 0.08, 0.62), CityBuild.T(bx, y + 0.94, z), CityBuild.lin("#c9a24a"))
		k += 1
	var benches: Array = []
	for b: Vector3 in bench_spots():
		benches.append(Transform3D(Basis(Vector3.UP, b.z).scaled(Vector3.ONE * 1.25), Vector3(b.x, CityPlan.SLAB_Y, b.y)))
		Props.collider_box(Vector3(1.6, 0.5, 0.5), Transform3D(Basis(Vector3.UP, b.z), Vector3(b.x, CityPlan.SLAB_Y + 0.25, b.y)), city)
	MapDressing.scatter(city, BENCH, benches, 0.4, true, 200.0)


static func _bus_stop(city: Node3D, trim: SurfaceTool, body: SurfaceTool, glow: SurfaceTool) -> void:
	var p := Vector3(232.0, CityPlan.SLAB_Y, CityPlan.N_Z1 - 1.1)
	var iron := CityBuild.lin("#2a2d33")
	for sx: float in [-1.9, 1.9]:
		Props.vc_box(trim, Vector3(0.1, 2.5, 0.1), CityBuild.T(p.x + sx, p.y + 1.25, p.z - 0.6), iron)
		Props.vc_box(trim, Vector3(0.1, 2.5, 0.1), CityBuild.T(p.x + sx, p.y + 1.25, p.z + 0.5), iron)
	Props.vc_box(body, Vector3(4.2, 0.12, 1.5), CityBuild.T(p.x, p.y + 2.55, p.z - 0.05), CityBuild.lin("#1f6b46"))
	var glass := Color("#bfe0ff")
	glass.a = 0.0
	CityBuild.quad(glow, Transform3D(Basis(), Vector3(p.x, p.y + 1.4, p.z - 0.6)), 3.7, 1.9, glass)
	CityBuild.quad(glow, Transform3D(Basis(Vector3.UP, PI), Vector3(p.x, p.y + 1.4, p.z - 0.62)), 3.7, 1.9, glass)
	Props.vc_box(body, Vector3(3.2, 0.1, 0.45), CityBuild.T(p.x, p.y + 0.5, p.z - 0.3), CityBuild.lin("#7a5236"))
	for sx: float in [-1.4, 1.4]:
		Props.vc_box(trim, Vector3(0.08, 0.5, 0.4), CityBuild.T(p.x + sx, p.y + 0.25, p.z - 0.3), iron)
	var lamp := Color("#fff0c8")
	lamp.a = 0.5
	Props.vc_box(glow, Vector3(3.6, 0.06, 0.2), CityBuild.T(p.x, p.y + 2.46, p.z - 0.05), lamp)
	# stop sign on a pole
	Props.vc_box(trim, Vector3(0.08, 3.0, 0.08), CityBuild.T(p.x + 2.7, p.y + 1.5, p.z + 0.4), iron)
	Props.vc_box(trim, Vector3(1.5, 0.5, 0.06), CityBuild.T(p.x + 2.7, p.y + 2.9, p.z + 0.4), CityBuild.lin("#1d4f8f"))
	CityBuild.label(city, CityBuild.T(p.x + 2.7, p.y + 2.9, p.z + 0.44), "BUS  Garland Av", 1.35, 0.36, Color("#ffffff"))
	Props.collider_box(Vector3(4.0, 2.6, 0.2), CityBuild.T(p.x, p.y + 1.3, p.z - 0.6), city)


## Subway-style stairs (decor): a railed stairwell with two green globe lamps and the line's name.
static func _subway(city: Node3D, trim: SurfaceTool, body: SurfaceTool, glow: SurfaceTool) -> void:
	var p := Vector3(266.0, CityPlan.SLAB_Y, CityPlan.S_Z0 + 1.35)
	var iron := CityBuild.lin("#1f3a2e")
	Props.vc_box(trim, Vector3(4.6, 0.03, 1.7), CityBuild.T(p.x, p.y + 0.02, p.z), Color(0.012, 0.012, 0.016))
	for s in 5:
		Props.vc_box(trim, Vector3(0.6, 0.03, 1.6), CityBuild.T(p.x - 1.7 + 0.75 * float(s), p.y + 0.035, p.z), Color(0.05, 0.05, 0.06).lerp(Color(0.012, 0.012, 0.016), float(s) / 4.0))
	for sz: float in [-0.9, 0.9]:
		Props.vc_box(trim, Vector3(4.7, 0.07, 0.07), CityBuild.T(p.x, p.y + 1.0, p.z + sz), iron)
		Props.vc_box(body, Vector3(4.8, 0.3, 0.16), CityBuild.T(p.x, p.y + 0.15, p.z + sz), CityBuild.lin("#8a8f99"))
		var x := -2.3
		while x <= 2.31:
			Props.vc_box(trim, Vector3(0.05, 1.0, 0.05), CityBuild.T(p.x + x, p.y + 0.5, p.z + sz), iron)
			x += 0.46
	Props.vc_box(trim, Vector3(0.07, 0.07, 1.8), CityBuild.T(p.x + 2.35, p.y + 1.0, p.z), iron)
	Props.vc_box(body, Vector3(0.16, 0.3, 1.9), CityBuild.T(p.x + 2.35, p.y + 0.15, p.z), CityBuild.lin("#8a8f99"))
	var globe := Color("#4dff8a")
	globe.a = 0.5
	for sz: float in [-0.9, 0.9]:
		Props.vc_box(trim, Vector3(0.1, 2.6, 0.1), CityBuild.T(p.x - 2.35, p.y + 1.3, p.z + sz), iron)
		Props.vc_box(glow, Vector3(0.36, 0.36, 0.36), CityBuild.T(p.x - 2.35, p.y + 2.75, p.z + sz), globe)
	Props.vc_box(trim, Vector3(0.08, 0.5, 1.9), CityBuild.T(p.x - 2.35, p.y + 2.25, p.z), CityBuild.lin("#1f6b46"))
	CityBuild.label(city, Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(p.x - 2.4, p.y + 2.25, p.z)), "Evergreen Line", 1.7, 0.36, Color("#ffffff"))
	Props.collider_box(Vector3(4.8, 1.0, 0.16), CityBuild.T(p.x, p.y + 0.5, p.z - 0.9), city)
	Props.collider_box(Vector3(4.8, 1.0, 0.16), CityBuild.T(p.x, p.y + 0.5, p.z + 0.9), city)
	Props.collider_box(Vector3(0.16, 1.0, 1.9), CityBuild.T(p.x + 2.35, p.y + 0.5, p.z), city)


## Hot cocoa and roast chestnut cart on the plaza.
static func _cart(city: Node3D, trim: SurfaceTool, body: SurfaceTool, glow: SurfaceTool) -> void:
	var p := Vector3(303.5, CityPlan.SLAB_Y, 335.0)
	var xf := Transform3D(Basis(Vector3.UP, 0.5), p)
	Props.vc_box(body, Vector3(2.2, 0.9, 1.1), xf * CityBuild.T(0, 0.85, 0), CityBuild.lin("#b3262b"))
	Props.vc_box(trim, Vector3(2.3, 0.08, 1.2), xf * CityBuild.T(0, 1.34, 0), CityBuild.lin("#e9dcc0"))
	for sx: float in [-1.0, 1.0]:
		Props.vc_box(trim, Vector3(0.07, 1.3, 0.07), xf * CityBuild.T(sx, 1.95, -0.5), CityBuild.lin("#c9a24a"))
		Props.vc_box(trim, Vector3(0.07, 1.3, 0.07), xf * CityBuild.T(sx, 1.95, 0.5), CityBuild.lin("#c9a24a"))
		Props.vc_box(trim, Vector3(0.12, 0.8, 0.8), xf * CityBuild.T(sx * 0.9, 0.4, 0), CityBuild.lin("#23262c"))
	for s in 6:
		var col := CityBuild.lin("#b3262b") if s % 2 == 0 else CityBuild.lin("#f1ead8")
		Props.vc_box(trim, Vector3(0.42, 0.08, 1.7), xf * CityBuild.T(-1.05 + 0.42 * float(s), 2.64, 0), col)
		Props.vc_box(trim, Vector3(0.42, 0.22, 0.05), xf * CityBuild.T(-1.05 + 0.42 * float(s), 2.52, 0.85), col)
	Props.vc_box(trim, Vector3(0.5, 0.42, 0.5), xf * CityBuild.T(-0.6, 1.6, 0), CityBuild.lin("#8a8f99"))
	Props.vc_box(trim, Vector3(0.6, 0.3, 0.5), xf * CityBuild.T(0.5, 1.52, 0), CityBuild.lin("#3a2a20"))
	var lamp := Color("#ffcf8f")
	lamp.a = 0.5
	Props.vc_box(glow, Vector3(0.22, 0.26, 0.22), xf * CityBuild.T(0, 2.4, 0), lamp)
	Props.vc_box(glow, Vector3(0.5, 0.05, 0.4), xf * CityBuild.T(0.5, 1.68, 0), Color(1.0, 0.45, 0.15, 0.5))
	CityBuild.label(city, xf * CityBuild.T(0, 0.9, 0.56), "Hot Cocoa & Chestnuts", 2.0, 0.4, Color("#ffe9b8"))
	Props.collider_box(Vector3(2.3, 1.4, 1.2), xf * CityBuild.T(0, 0.7, 0), city)
	CityStreet.night_light(city, p + Vector3(0, 2.2, 0.8), Color("#ffc98f"), 1.6, 7.0)
	CityStreet.pool(Vector3(p.x, CityPlan.SLAB_Y + 0.05, p.z), 4.0, "#ffc98f")


## Terrace tables: [{pos: Vector2, chairs: [Vector3(x, z, yaw the sitter faces)]}]
static func terrace_tables() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for side: float in [-1.0, 1.0]:
		var wall_x := 277.0 if side < 0.0 else 313.0
		for row in 2:
			for i in 3:
				var tx := wall_x - side * (2.0 + 2.5 * float(row))
				var tz := 337.0 + 3.0 * float(i) + (0.6 if row == 1 else 0.0)
				var chairs: Array[Vector3] = []
				chairs.append(Vector3(tx, tz - 0.85, 0.0))
				chairs.append(Vector3(tx, tz + 0.85, PI))
				out.append({"pos": Vector2(tx, tz), "chairs": chairs})
	return out


static func _terraces(city: Node3D, trim: SurfaceTool, body: SurfaceTool, glow: SurfaceTool) -> void:
	var iron := CityBuild.lin("#23262c")
	var y := CityPlan.SLAB_Y
	var k := 0
	for t: Dictionary in terrace_tables():
		var tp: Vector2 = t["pos"]
		var wood := CityBuild.lin("#8a5a3a") if tp.x < 295.0 else CityBuild.lin("#2f5a4a")
		Props.vc_box(trim, Vector3(0.09, 0.72, 0.09), CityBuild.T(tp.x, y + 0.36, tp.y), iron)
		Props.vc_box(trim, Vector3(0.45, 0.04, 0.45), CityBuild.T(tp.x, y + 0.02, tp.y), iron)
		Props.vc_box(body, Vector3(0.85, 0.06, 0.85), CityBuild.T(tp.x, y + 0.75, tp.y), CityBuild.lin("#e9dcc0"))
		var candle := Color("#ffb347")
		candle.a = 0.5
		Props.vc_box(glow, Vector3(0.09, 0.14, 0.09), CityBuild.T(tp.x, y + 0.85, tp.y), candle)
		for ch: Vector3 in t["chairs"]:
			var cx := Transform3D(Basis(Vector3.UP, ch.z), Vector3(ch.x, y, ch.y))
			Props.vc_box(body, Vector3(0.46, 0.06, 0.46), cx * CityBuild.T(0, 0.46, 0), wood)
			Props.vc_box(body, Vector3(0.46, 0.5, 0.06), cx * CityBuild.T(0, 0.74, -0.21), wood)
			for lx: float in [-0.19, 0.19]:
				for lz: float in [-0.19, 0.19]:
					Props.vc_box(trim, Vector3(0.045, 0.46, 0.045), cx * CityBuild.T(lx, 0.23, lz), iron)
		Props.collider_box(Vector3(0.85, 0.8, 0.85), CityBuild.T(tp.x, y + 0.4, tp.y), city)
		k += 1
	# patio heaters (a glowing head on a pole) and planters that fence the terrace off
	var heat := Color("#ff8a3a")
	heat.a = 0.5
	for side: float in [-1.0, 1.0]:
		var wall_x := 277.0 if side < 0.0 else 313.0
		for hz: float in [338.5, 341.8]:
			var hx := wall_x - side * 3.3
			Props.vc_box(trim, Vector3(0.4, 0.5, 0.4), CityBuild.T(hx, y + 0.25, hz), CityBuild.lin("#8a8f99"))
			Props.vc_box(trim, Vector3(0.08, 1.7, 0.08), CityBuild.T(hx, y + 1.3, hz), CityBuild.lin("#8a8f99"))
			Props.vc_box(glow, Vector3(0.3, 0.3, 0.3), CityBuild.T(hx, y + 2.15, hz), heat)
			Props.vc_box(trim, Vector3(0.9, 0.06, 0.9), CityBuild.T(hx, y + 2.38, hz), CityBuild.lin("#8a8f99"))
		CityStreet.night_light(city, Vector3(wall_x - side * 3.3, y + 2.3, 340.0), Color("#ffb070"), 1.8, 8.0)
		CityStreet.pool(Vector3(wall_x - side * 3.0, CityPlan.SLAB_Y + 0.05, 338.5), 6.5, "#ffb070")
		var px := wall_x - side * 6.3
		for pz: float in [336.4, 340.2, 344.0]:
			Props.vc_box(body, Vector3(0.6, 0.6, 1.6), CityBuild.T(px, y + 0.3, pz), CityBuild.lin("#5a3b26"))
			Props.vc_box(body, Vector3(0.5, 0.55, 1.5), CityBuild.T(px, y + 0.8, pz), CityBuild.lin("#1f6b3a"))
			CityStreet.bulb_string(null, Vector3(px, y + 1.15, pz - 0.7), Vector3(px, y + 1.15, pz + 0.7), 0 if side < 0.0 else 4, 0.0, 0.3, 0.7)


static func _cars(city: Node3D) -> void:
	var by_model: Dictionary = {}
	var k := 0
	for bay: Vector2 in CityBuild.parking_bays():
		k += 1
		if (k * 7 + 3) % 5 < 2:
			continue    # an empty bay now and then
		var m: String = CARS[(k * 5 + 1) % CARS.size()]
		if not by_model.has(m):
			by_model[m] = []
		var yaw := PI * 0.5 if bay.y < CityPlan.AVE_Z else -PI * 0.5
		(by_model[m] as Array).append([bay, yaw])
	for m: String in by_model:
		var probe := Props.kenney("car-kit", m, 1.0, 0.3)
		if probe == null:
			continue
		var bb := Props.bounds(probe)
		probe.free()
		var xs: Array = []
		for row: Array in by_model[m]:
			var bay: Vector2 = row[0]
			xs.append(Transform3D(Basis(Vector3.UP, row[1]).scaled(Vector3.ONE * 1.6), Vector3(bay.x, 0.09 - bb.position.y * 1.6, bay.y)))
			Props.collider_box(Vector3(bb.size.x * 1.6, bb.size.y * 1.6, bb.size.z * 1.6), Transform3D(Basis(Vector3.UP, row[1]), Vector3(bay.x, 0.09 + bb.size.y * 0.8, bay.y)), city)
		MapDressing.scatter(city, CAR_KIT + m + ".glb", xs, 0.35, true, 200.0)


static func _people(city: Node3D) -> void:
	Townsfolk.spawn_crowd(city, Rect2(178, 317.6, 110, 1.9), 3, 77101)
	Townsfolk.spawn_crowd(city, Rect2(302, 317.6, 54, 1.9), 2, 77201)
	Townsfolk.spawn_crowd(city, Rect2(284, 333, 22, 3.0), 3, 77301)
	Townsfolk.spawn_crowd(city, Rect2(211, 332.4, 42, 2.0), 2, 77401)
