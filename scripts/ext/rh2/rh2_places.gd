extends RefCounted
## --- rh2 seat --- Country places on the new map (docs/full/MAP_PLAN.md section 5). Loaded by path (no class_name).
## Everything here runs only when MapPlan.on() (MapBuilder.build's new-map branch calls build()).
##   build(root)        the country places whose builders today live in MapDressing / MapExpansion / MapDense / Poi
##                      (none of those run on the new map): each is built by its own (today's) builder inside one
##                      node "PlanPlace_<id>" while MapBuilder.height() answers in that frame (MapBuilder.frame_on),
##                      then the node is moved onto its pad (MapPlan.rehouse_xf). Places with no single today spot
##                      (tree farm, windmills, lake park) have the row [0, 0, 0]: their numbers are the pad's own.
##   livestock_yard(f)  Bramble Livestock Market's yard round its re-housed shop: a rail fence round the yard, a
##                      holding pen, a loading ramp a trailer backs up to, open snow to turn a pickup and trailer.

const WOOD := Color("#8b5e3c")
const WOOD_DARK := Color("#6b4a32")
const PLANK := Color("#b98a5a")
const K := "res://assets/models/kenney/"
const HOL := "res://assets/models/cartoon/kaykit-holiday-bits/"
const HEX := "res://assets/models/cartoon/kaykit-medieval-hexagon/"


static func build(root: Node3D) -> void:
	if not MapPlan.on():
		return
	var t0 := Time.get_ticks_msec()
	var part := MapPlan.part_root(root, "PlanCountry")
	var done: Array = []
	if MapPlan.rehoused("sledhill"):
		_sled_hill(part)
		done.append("sledhill")
	for id: String in ["raceway", "castle", "dragstrip", "treefarm", "windmills", "campground", "northpole", "lumber", "auction", "snowberry", "pondpark"]:
		if not MapPlan.rehoused(id):
			continue
		if id == "raceway":
			PoiRaceway.build(part)   # its own frame (PX) for the paddock, the plan's circuit in world numbers
			done.append(id)
			continue
		_framed(part, id)
		done.append(id)
	print("[rh2] country places on their pads: %s (%d ms)" % [", ".join(done), Time.get_ticks_msec() - t0])


static func _build_one(id: String, f: Node3D) -> void:
	match id:
		"treefarm":
			_tree_farm(f)
		"windmills":
			_windmills(f)
		"campground":
			MapExpansion._campground(f)
		"northpole":
			MapExpansion._north_pole(f)
		"lumber":
			MapExpansion._lumber_mill(f)
		"auction":
			_auction(f)
		"snowberry":
			_snowberry(f)
		"pondpark":
			_lake_park(f)
		"castle":
			var c := PoiCastle.new()
			c.name = "SnowcrownCastle"
			c._construct()
			f.add_child(c)
		"dragstrip":
			DragStrip.build(f)
			DragStrip.build_surfaces(f)


## Sled Hill on the new map: the hill is the plan's own ground (Sled Hill Road climbs it); the top is the highest
## ground within 110 m behind the pad. The hut, its "pull the sleds up" board and the sign stand on the pad by the
## road; sleds, the flag and snowmen up top (world numbers; MapBuilder.sled_top() tells Game where sleds go).
static func find_sled_top() -> Vector2:
	var a := MapPlan.anchor("sledhill")
	var best := Vector2(a.origin.x, a.origin.z)
	var bh := -INF
	for zi in range(-11, 3):
		for xi in range(-8, 9):
			var w := a * Vector3(xi * 10.0, 0.0, zi * 10.0)
			if MapPlan.on_road(w.x, w.z, 3.0) or MapPlan.water_at(w.x, w.z) != "":
				continue
			var h := MapPlan.height(w.x, w.z)
			if h > bh:
				bh = h
				best = Vector2(w.x, w.z)
	return best


static func _sled_hill(part: Node3D) -> void:
	var s := Node3D.new()
	s.name = "PlanPlace_sledhill"
	part.add_child(s)
	var a := MapPlan.anchor("sledhill")
	var tv := MapBuilder.sled_top()
	var top := Vector3(tv.x, 0, tv.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6060
	for i in 8:
		var an := rng.randf() * TAU
		var d := rng.randf_range(10.0, 30.0)
		var p := top + Vector3(cos(an) * d, 0, sin(an) * d)
		if MapPlan.on_road(p.x, p.z, 1.0):
			continue
		var sl := Props.kenney("holiday-kit", "sled", 2.6)
		if sl:
			s.add_child(sl)
			sl.position = Vector3(p.x, MapBuilder.height(p.x, p.z), p.z)
			sl.rotation.y = an
	var hut := Node3D.new()
	hut.name = "SledHut"
	s.add_child(hut)
	hut.transform = a
	# the pad keeps the hill's shape (level: false): heights in the hut's frame from the plan's ground
	MapBuilder.frame_xf = a
	MapBuilder.frame_inv = a.affine_inverse()
	MapBuilder.frame_on = true
	_hut_on_slope(hut, Vector3(-14.0, 0.0, 6.0), Vector3(8.0, 3.6, 5.5), Color("#a86b3c"), Color("#5b3a22"))
	var board_y := MapBuilder.height(-14.0, 9.6)
	var snow_y: Array = []
	for i in 3:
		snow_y.append(MapBuilder.height(4.0 + i * 3.0, -6.0))
	MapBuilder.frame_on = false
	Interactable.make(hut, a * Vector3(-14.0, board_y + 0.8, 9.6), 3.5,
		func(_p: Node) -> String: return "E: Pull all the sleds back up the hill",
		func(_p: Node) -> void: Game.request("sleds_up"), "SledsUp")
	var flag := Props.box(Vector3(0.2, 6, 0.2), Color("#ecf0f1"), Vector3(top.x, MapBuilder.height(top.x, top.z) + 3, top.z), s, 0.0)
	Props.box(Vector3(0.1, 1.2, 2.0), Color("#e74c3c"), flag.position + Vector3(0, 2.4, 1.0), s, 0.0)
	for i in 3:
		var sm := Props.load_model("res://assets/models/props/snowman_cartoon.glb", 1.4, 0.3)
		if sm:
			hut.add_child(sm)
			sm.position = Vector3(4.0 + i * 3.0, float(snow_y[i]), -6.0)
	print("[rh2] sled hill: top %s (%.1f m over the pad), hut on the pad by Sled Hill Road" % [str(top.snappedf(0.1)), MapPlan.height(top.x, top.z) - a.origin.y])


## A hut on a slope (MapDressing._barn's look): its floor at the lowest corner, the uphill side dug into the hill.
## Called inside a frame (MapBuilder.frame_on): heights are the frame's.
static func _hut_on_slope(root: Node3D, pos: Vector3, size: Vector3, wall: Color, roof: Color) -> void:
	var lo := INF
	for o: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		lo = minf(lo, MapBuilder.height(pos.x + o.x * size.x * 0.5, pos.z + o.y * size.z * 0.5))
	var b := Node3D.new()
	root.add_child(b)
	b.position = Vector3(pos.x, lo, pos.z)
	Props.box(size, wall, Vector3(0, size.y * 0.5, 0), b)
	Props.prism(Vector3(size.x + 1.0, size.y * 0.65, size.z + 0.6), roof, Vector3(0, size.y + size.y * 0.325, 0), b, 0.9)
	Props.box(Vector3(size.x * 0.45, size.y * 0.7, 0.3), Color("#f4efe6"), Vector3(0, size.y * 0.35, size.z * 0.5 + 0.1), b, 0.3)
	Props.collider_box(size, Transform3D(Basis(), b.position + Vector3(0, size.y * 0.5, 0)), root)


## Build a place with its today builder inside one node, heights answered in its frame, then move the node.
static func _framed(part: Node3D, id: String) -> Node3D:
	var f := Node3D.new()
	f.name = "PlanPlace_" + id
	part.add_child(f)
	var xf := MapPlan.rehouse_xf(id)
	MapBuilder.frame_xf = xf
	MapBuilder.frame_inv = xf.affine_inverse()
	MapBuilder.frame_on = true
	_build_one(id, f)
	MapBuilder.frame_on = false
	f.transform = xf
	return f


# ---------------------------------------------------------------- places drawn in the pad's own numbers (+Z = street)
## Evergreen Acres: rows of U-cut trees, the grain barn, the sign by the road (as MapDense._tree_farm).
static func _tree_farm(n: Node3D) -> void:
	var xfs: Array = []
	for ix in 8:
		for iz in 6:
			var x := -19.0 + ix * 5.4
			var z := -16.0 + iz * 5.0
			xfs.append(MapDressing._xf(x, z, float(ix * 7 + iz) * 0.9, 0.55 + float((ix * 3 + iz) % 4) * 0.12, -0.05))
	MapDressing.scatter(n, HOL + "christmas_tree_withoutLights.glb", xfs, 0.6, true, 450.0)
	var barn := Props.load_model(HEX + "building_grain.glb", 3.6, 1.0)
	if barn:
		n.add_child(barn)
		barn.position = Vector3(19.5, MapBuilder.height(19.5, 13.0), 13.0)
		MapBuilder._box_collider_for(barn, n)


## Five windmills in a row along the back of the pad, sails to the street (as MapExpansion._windmills).
static func _windmills(root: Node3D) -> void:
	for x: float in [-22.0, -11.0, 0.0, 11.0, 22.0]:
		var w := Node3D.new()
		w.name = "Windmill"
		root.add_child(w)
		var zz := -6.0 if int(x) % 22 == 0 else -2.0
		w.position = Vector3(x, MapBuilder.height(x, zz), zz)
		w.rotation.y = PI   # the hub sits at local -Z: turn it to the street
		var tower := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.6
		cm.bottom_radius = 3.0
		cm.height = 16.0
		tower.mesh = cm
		tower.material_override = Toon.mat(Color("#f1ece2"), 0.6)
		tower.position = Vector3(0, 8, 0)
		w.add_child(tower)
		var cap := MeshInstance3D.new()
		var cc := CylinderMesh.new()
		cc.top_radius = 0.1
		cc.bottom_radius = 2.0
		cc.height = 3.0
		cap.mesh = cc
		cap.material_override = Toon.mat(Color("#b5403a"), 1.0)
		cap.position = Vector3(0, 17.5, 0)
		w.add_child(cap)
		var hub := Node3D.new()
		hub.set_script(load("res://scripts/spinner.gd"))
		hub.position = Vector3(0, 15.5, -2.4)
		w.add_child(hub)
		for k in 4:
			var blade := Props.box(Vector3(1.2, 8.0, 0.15), Color("#e9e2cf"), Vector3(0, 4.2, 0), hub, 0.3)
			var arm := Node3D.new()
			hub.add_child(arm)
			arm.rotation.z = k * PI * 0.5
			hub.remove_child(blade)
			arm.add_child(blade)
		Props.collider_box(Vector3(5, 16, 5), Transform3D(Basis(), w.position + Vector3(0, 8, 0)), root)
	MapBuilder._sign(root, Vector3(-8.0, 0.0, 14.5), "Old Creek Windmills", 0.0, 1.1)


## Horse auction ring, barn and bleachers (MapDressing._horse_auction) and the grandstand beside the ring.
static func _auction(root: Node3D) -> void:
	MapDressing._horse_auction(root)
	var base := Vector3(168.0, MapBuilder.height(168.0, -121.0), -121.0)
	for i in 4:
		Props.box(Vector3(26, 0.5, 2.2), Color("#c0392b") if i % 2 == 0 else Color("#ecf0f1"), base + Vector3(0, 0.3 + i * 0.7, i * 2.0), root, 0.7)
	Props.collider_box(Vector3(26, 3.0, 9.0), Transform3D(Basis(), base + Vector3(0, 1.5, 3.0)), root)
	MapBuilder._sign(root, Vector3(base.x, 0.0, base.z - 2.5), "Snowy Sprint Grandstand", PI, 1.0, 2.6)   # on its own posts


## Snowberry Farm (the farm part of MapDressing._farms): barn, silo, a field in rows, its fence, hay, the sign.
static func _snowberry(f: Node3D) -> void:
	MapDressing._barn(f, Vector3(-68, 0, 36), PI * 0.5, Color("#c46a3a"), Color("#6b3d2a"), Vector3(10, 6, 12))
	MapDressing._silo(f, Vector3(-74, 0, 50), 11.0, Color("#d9d4c8"))
	MapDressing._field(f, Rect2(-58, 48, 28, 14), true, Color("#7a5a44"))   # smaller than today's: the farm's level pad is 49 x 33 m
	MapBuilder._fence_rect(f, Rect2(-60, 46, 32, 17), "snowberry")
	var hay: Array = []
	for i in 10:
		hay.append(MapDressing._xf(-77.0 + (i % 5) * 2.0, 26.0 + (i / 5) * 2.0, 0.0, 1.2))
	MapDressing.scatter(f, "res://assets/models/props/hay_bale.glb", hay, 1.0, true)


## The lake park by Glimmerfrost Lake: a warming hut, a campfire with benches round it, lamp posts, a sign
## (today's pond park stood round the town pond, which the new map does not have; its hut and fire move here).
static func _lake_park(pk: Node3D) -> void:
	MapDressing._barn(pk, Vector3(-7.0, 0.0, -3.0), 0.0, Color("#a86b3c"), Color("#5b3a22"), Vector3(6, 3.5, 6))
	var c := Vector3(5.0, 0.0, 0.0)
	var fire := Props.kenney("nature-kit", "campfire_logs", 3.0, 0.2)
	if fire:
		pk.add_child(fire)
		fire.position = Vector3(c.x, MapBuilder.height(c.x, c.z), c.z)
		var fl := OmniLight3D.new()
		fl.light_color = Color(1.0, 0.6, 0.3)
		fl.light_energy = 2.0
		fl.omni_range = 10.0
		fl.position = Vector3(0, 0.8, 0)
		fl.add_to_group("always_light")
		fire.add_child(fl)
	var benches: Array = []
	for i in 4:
		var a := PI * 0.25 + float(i) * PI * 0.5
		var bp := c + Vector3(cos(a), 0, sin(a)) * 4.2
		benches.append(MapDressing._xf(bp.x, bp.z, atan2(c.x - bp.x, c.z - bp.z), 2.2))
	MapDressing.scatter(pk, MapDressing.PROPS + "bench_cartoon.glb", MapDressing._rescale(benches, 1.25 / 2.2), 0.4, true, 250.0)
	for lp: Vector3 in [Vector3(-11.0, 0, 6.0), Vector3(11.0, 0, 6.0)]:
		MapBuilder._lamp(pk, lp, Color(1.0, 0.85, 0.6))


## The yard, in the pad's own frame (MapPlan.anchor: +Z looks at Valley Road, floor 0 = the pad). The shop shell
## (MapBuilder._build_rehoused_shops) stands at the front middle (local z 6..18); the rest of the 63 x 38.5 m box:
## pen on the left, ramp in the middle, turning room for a trailer on the right. The market_ramp spot moves to
## the ramp's high end, where a trailer's tail should stop.
static func livestock_yard(root: Node3D) -> void:
	if not MapPlan.rehoused("livestock"):
		return
	var a := MapPlan.anchor("livestock")
	var n := Node3D.new()
	n.name = "PlanYard_livestock"
	root.add_child(n)
	n.transform = a
	var st := Props.vc_begin()
	var hx := 31.0
	var back := -19.0
	var front := 18.5
	# rail fence round the sides and the back (the front stays open to the street)
	_fence(st, n, Vector2(-hx, front), Vector2(-hx, back))
	_fence(st, n, Vector2(-hx, back), Vector2(hx, back))
	_fence(st, n, Vector2(hx, back), Vector2(hx, front - 9.0))   # leaves the drive along the right side open
	# the holding pen (left), its gate gap faces the ramp
	_fence(st, n, Vector2(-hx, 4.0), Vector2(-9.0, 4.0))
	_fence(st, n, Vector2(-9.0, 4.0), Vector2(-9.0, -2.5))
	_fence(st, n, Vector2(-9.0, -6.5), Vector2(-9.0, back))
	# loading ramp: from the pen gate (ground) up to trailer-bed height at x 0, side boards, a landing
	var lo := Vector3(-8.6, 0.0, -4.5)
	var hi := Vector3(-0.6, 0.85, -4.5)
	var mid := (lo + hi) * 0.5
	var len := Vector2(hi.x - lo.x, hi.y - lo.y).length()
	var tilt := atan2(hi.y - lo.y, hi.x - lo.x)
	var rb := Basis(Vector3(0, 0, 1), tilt)
	Props.vc_box(st, Vector3(len, 0.12, 2.6), Transform3D(rb, mid), PLANK)
	for k in 8:
		var t := (float(k) + 0.5) / 8.0
		Props.vc_box(st, Vector3(0.08, 0.05, 2.6), Transform3D(rb, lo.lerp(hi, t) + rb * Vector3(0, 0.08, 0)), WOOD_DARK)
	for sz: float in [-1.35, 1.35]:
		Props.vc_box(st, Vector3(len, 0.9, 0.1), Transform3D(rb, mid + Vector3(0, 0.5, sz)), WOOD)
	Props.vc_box(st, Vector3(1.6, 0.85, 2.8), Transform3D(Basis(), Vector3(0.2, 0.425, -4.5)), WOOD_DARK)   # landing the trailer backs onto
	for sx: float in [-0.5, 0.9]:
		for sz: float in [-1.35, 1.35]:
			Props.vc_box(st, Vector3(0.18, 1.6, 0.18), Transform3D(Basis(), Vector3(sx, 0.8, -4.5 + sz)), WOOD_DARK)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	n.add_child(body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(len, 0.12, 2.6)
	cs.shape = bs
	cs.transform = Transform3D(rb, mid)
	body.add_child(cs)
	var cs2 := CollisionShape3D.new()
	var bs2 := BoxShape3D.new()
	bs2.size = Vector3(1.6, 0.85, 2.8)
	cs2.shape = bs2
	cs2.position = Vector3(0.2, 0.425, -4.5)
	body.add_child(cs2)
	# hay bales and a water trough in the pen, a sign on the fence by the street
	for q: Vector3 in [Vector3(-26.0, 0.0, -14.0), Vector3(-24.6, 0.0, -14.2), Vector3(-25.3, 0.6, -14.1)]:
		Props.vc_box(st, Vector3(1.2, 0.6, 0.8), Transform3D(Basis(), q + Vector3(0, 0.3, 0)), Color("#d8b65a"))
	Props.vc_box(st, Vector3(3.0, 0.5, 0.8), Transform3D(Basis(), Vector3(-16.0, 0.25, 1.8)), Color("#5f6b74"))
	Props.vc_commit(st, n, 0.5, 260.0)
	MapBuilder._sign(n, Vector3(-hx + 3.0, 0.001, front - 0.5), "LOADING RAMP\nIN THE YARD", 0.0, 0.8, 2.2)
	Spots.put("market_ramp", a * Vector3(1.6, 0.0, -4.5))
	print("[rh2] livestock yard on its pad: fence, pen, ramp; market_ramp at %s" % str((a * Vector3(1.6, 0.0, -4.5)).snappedf(0.1)))


## A two-rail ranch fence on the level pad (y 0), posts every 2.6 m, one thin collider.
static func _fence(st: SurfaceTool, parent: Node3D, a: Vector2, b: Vector2) -> void:
	var length := a.distance_to(b)
	var posts := int(length / 2.6) + 1
	for k in posts + 1:
		var p := a.lerp(b, float(k) / float(posts))
		Props.vc_box(st, Vector3(0.2, 1.3, 0.2), Transform3D(Basis(), Vector3(p.x, 0.6, p.y)), WOOD.darkened(0.12))
	for ry: float in [0.5, 1.0]:
		Props.vc_beam(st, Vector3(a.x, ry, a.y), Vector3(b.x, ry, b.y), 0.13, WOOD)
	var c := (a + b) * 0.5
	var d := b - a
	Props.collider_box(Vector3(0.2, 1.2, length), Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), Vector3(c.x, 0.6, c.y)), parent)
