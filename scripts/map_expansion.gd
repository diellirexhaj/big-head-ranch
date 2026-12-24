class_name MapExpansion
extends RefCounted
## More of the world: Pinewood Heights + Riverside suburbs, East Avenue shops in Newer City,
## train station, North Pole Lodge (Santa), Sled Hill, lumber mill, campground, windmills, rural houses.
## Deterministic so every peer builds the same world.

const K := "res://assets/models/kenney/"
## Filler-office plots on East Avenue that feature seats build on (arcade hall, tuning garage).
const FREED_PLOTS: Array[Vector2] = [Vector2(313, 175), Vector2(277, 175), Vector2(277, 200)]


static func build(root: Node3D) -> void:
	var e := Node3D.new()
	e.name = "Expansion"
	root.add_child(e)
	_suburb(e, "Pinewood Heights", [-180.0, -240.0], -80.0, 122.0, 0.0, 11, ["Pinewood Ave", "Spruce Ave"])
	_suburb(e, "Riverside", [190.0, 250.0], -62.0, 142.0, 75.0, 22, ["Willow Way", "Birch Way"])
	_east_avenue(e)
	_old_town_extras(e)
	_back_street(e)
	_train_station(e)
	_north_pole(e)
	_sled_hill(e)
	_lumber_mill(e)
	_campground(e)
	_windmills(e)
	_rural_houses(e)
	if OS.get_environment("BHR_NOSIGNS") != "1":   # dev switch: measure draw calls without the signs
		MapSigns.build(e)


static func _lamps(root: Node3D, points: Array) -> void:
	var poles: Array = []
	var bulbs: Array = []
	for p in points:
		var v: Vector3 = p
		v.y = MapBuilder.height(v.x, v.z)
		poles.append(Transform3D(Basis(), v + Vector3(0, 1.8, 0)))
		bulbs.append(Transform3D(Basis(), v + Vector3(0, 3.7, 0)))
	var pm := BoxMesh.new()
	pm.size = Vector3(0.16, 3.6, 0.16)
	MapDressing._mm_prim(root, pm, poles, Toon.mat(Color("#2f3542"), 0.5))
	var bm := SphereMesh.new()
	bm.radius = 0.28
	bm.height = 0.56
	MapDressing._mm_prim(root, bm, bulbs, Toon.mat(Color("#ffd28a"), 0.0, 2.5))


# ======================================================================== suburbs
static func _suburb(root: Node3D, title: String, streets: Array, x0: float, x1: float, cross_x: float, seed_v: int, street_names: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var s := Node3D.new()
	s.name = title.replace(" ", "")
	root.add_child(s)
	var lamps: Array = []
	for si in streets.size():
		var z: float = streets[si]
		var x := x0
		while x <= x1:
			if absf(x - cross_x) > 11.0:
				MapDressing._house(s, rng, Vector3(x, 0, z - 17.0), 0.0, rng.randf() < 0.4)
				MapDressing._house(s, rng, Vector3(x, 0, z + 17.0), PI, rng.randf() < 0.4)
			lamps.append(Vector3(x + 11.0, 0, z + 6.0))
			x += 22.0
		MapBuilder._sign(s, Vector3(x0 - 4.0, 0, z - 6.0), String(street_names[si]), 0.0, 1.0)
	_lamps(s, lamps)
	# a little park between the streets
	var pz: float = (float(streets[0]) + float(streets[1])) * 0.5
	var px := cross_x + 30.0
	var tree := Props.kenney("holiday-kit", "tree-decorated-snow", 2.6)
	if tree:
		s.add_child(tree)
		tree.position = Vector3(px, MapBuilder.height(px, pz), pz)
	for i in 3:
		var sm := Props.load_model("res://assets/models/props/snowman_cartoon.glb", 1.3, 0.3) if i < 2 else Props.kenney("holiday-kit", "reindeer", 2.0)
		if sm:
			s.add_child(sm)
			var a := float(i) / 3.0 * TAU
			sm.position = Vector3(px + cos(a) * 5.0, MapBuilder.height(px, pz), pz + sin(a) * 5.0)
	MapBuilder._sign(s, Vector3(cross_x + 6.0, 0, float(streets[0]) + (8.0 if float(streets[0]) > 0 else -8.0)), title, 0.0, 1.4, 2.6)
	Townsfolk.spawn_crowd(s, Rect2(x0, float(streets[0]) + 4.0, x1 - x0, 3.0), 3, seed_v * 100)
	Townsfolk.spawn_crowd(s, Rect2(px - 8.0, pz - 8.0, 16.0, 16.0), 2, seed_v * 100 + 50)


# ======================================================================== East Avenue (Newer City shops)
static func _shopfront(root: Node3D, model: String, pos: Vector3, face_x: float, tint: Color, title: String, lights: bool, door_col: Color = Color("#8a3f33"), front_id: String = "", deco: Array = []) -> Node3D:
	var b := Props.kenney("city-kit-commercial", model, MapBuilder.TOWN_SCALE, 1.0, tint)
	var y0 := MapBuilder.height(pos.x, pos.z)
	var fx := pos.x + face_x * 6.5
	var wide := 12.0
	var top := y0 + 9.0
	if b:
		root.add_child(b)
		b.position = Vector3(pos.x, y0, pos.z)
		b.rotation.y = PI * 0.5 * face_x  # face_x = -1: door faces -X, +1: faces +X
		MapBuilder._box_collider_for(b, root)
		var aabb := MapBuilder._world_aabb(b)
		fx = aabb.position.x if face_x < 0 else aabb.end.x
		wide = aabb.size.z
		top = aabb.end.y
		if lights:
			# along the roof edge, clear of the door and the name board
			var y := aabb.end.y - 0.35
			MapBuilder.string_lights(root, [[Vector3(fx + face_x * 0.2, y, aabb.position.z + 0.5), Vector3(fx + face_x * 0.2, y, aabb.end.z - 0.5)]], 0.3, 0.55)
	if front_id != "":
		# a one-storey shop front built out to the pavement: its door is exactly where "E: Enter" pops up
		var sp: Array = MapBuilder.SHOP_SPOTS[front_id]
		MapSigns.storefront(root, front_id, Vector2(float(sp[0]), float(sp[1])), face_x, fx, title.get_slice("
", 0), deco[0], deco[1])
		return b
	# a real front door where you press E, with the name board on the wall right above it
	_door_front(root, Vector3(fx, y0, pos.z), face_x, door_col)
	var sc := MapBuilder._fit_sign_scale(title, wide * 0.9, 1.6)
	var lines := title.count("
") + 1
	var sign_y := minf(3.75 + (0.37 + 0.24 * lines) * sc, top - y0 - 0.3)
	MapBuilder._sign(root, Vector3(fx + face_x * 0.12, 0, pos.z), title, face_x * PI * 0.5, sc, maxf(sign_y, 3.3))
	return b


## Front door for a shop whose facade looks along X: door with a lit pane, cream surround, stone step,
## doormat, a small snow-topped canopy, a swept path to the kerb, two little trees and a warm lamp.
static func _door_front(root: Node3D, o: Vector3, face_x: float, door_col: Color) -> void:
	var bas := Basis(Vector3.UP, face_x * PI * 0.5)  # local +z = out of the wall, local x = along it
	var st := Props.vc_begin()
	var cream := Color("#f1e7d2")
	var box := func(size: Vector3, at: Vector3, col: Color) -> void:
		Props.vc_box(st, size, Transform3D(bas, o + bas * at), col)
	box.call(Vector3(2.5, 3.0, 0.5), Vector3(0, 1.5, 0.0), cream)
	box.call(Vector3(1.4, 2.3, 0.12), Vector3(0, 1.25, 0.25), door_col)
	box.call(Vector3(0.8, 0.8, 0.14), Vector3(0, 1.75, 0.26), Color("#ffdf9a"))
	box.call(Vector3(0.08, 0.2, 0.08), Vector3(0.5, 1.15, 0.34), Color("#d8b25a"))
	box.call(Vector3(2.8, 0.1, 1.1), Vector3(0, 0.05, 0.8), Color("#b9b4ab"))
	box.call(Vector3(1.4, 0.04, 0.7), Vector3(0, 0.12, 0.85), Color("#b8443c"))
	box.call(Vector3(2.2, 0.03, 3.4), Vector3(0, 0.035, 3.0), Color("#cfc6b8"))
	# canopy with a snow cap
	box.call(Vector3(3.0, 0.14, 1.5), Vector3(0, 3.07, 0.95), door_col)
	box.call(Vector3(3.1, 0.2, 0.08), Vector3(0, 2.98, 1.72), cream)
	box.call(Vector3(3.08, 0.1, 1.56), Vector3(0, 3.19, 0.95), Color("#eef2f7"))
	for sx in [-1.0, 1.0]:
		Props.vc_beam(st, o + bas * Vector3(sx * 1.35, 2.25, 0.27), o + bas * Vector3(sx * 1.35, 3.0, 1.55), 0.07, Color("#33302c"))
	Props.vc_commit(st, root, 0.35, 220.0)
	var trees: Array = []
	for sx in [-1.0, 1.0]:
		var tp := o + bas * Vector3(sx * 2.05, 0.02, 0.75)
		trees.append(Transform3D(Basis(Vector3.UP, sx + o.z).scaled(Vector3.ONE * 1.0), tp))
		Props.collider_box(Vector3(0.6, 1.7, 0.6), Transform3D(Basis(), tp + Vector3(0, 0.85, 0)), root)
	MapDressing.scatter(root, "res://assets/models/kenney/holiday-kit/tree-decorated-snow.glb", trees, 0.3, true, 160.0)
	MapBuilder._night_light(root, o + bas * Vector3(0, 2.5, 2.0), Color("#ffc98a"), 2.2, 9.0)


static func _east_avenue(root: Node3D) -> void:
	var a := Node3D.new()
	a.name = "EastAvenue"
	root.add_child(a)
	var deco: Array = [[], []]   # wreaths, little trees of the four service-shop fronts
	_shopfront(a, "building-e", Vector3(313, 0, -70), -1.0, Color("#d4ecd9"), "FreshMart Supermarket", true)
	_shopfront(a, "building-c", Vector3(277, 0, -70), 1.0, Color("#f7ebc4"), "Snowdrift Realty", false, Color("#8a3f33"), "realty", deco)
	var casino := _shopfront(a, "building-h", Vector3(313, 0, -100), -1.0, Color("#f2c9d3"), "Tumbletop Toys", true, Color("#8a3f33"), "casino", deco)
	if casino:
		var aabb := MapBuilder._world_aabb(casino)
		var segs: Array = []
		for k in 2:   # two more rows under the roof-edge string, all above the name board
			var y := aabb.end.y - 1.4 - k * 1.3
			segs.append([Vector3(aabb.position.x - 0.3, y, aabb.position.z), Vector3(aabb.position.x - 0.3, y, aabb.end.z)])
		MapBuilder.string_lights(a, segs, 0.1, 0.45)
	# clinic: white with a big red cross
	var clinic := _shopfront(a, "building-b", Vector3(277, 0, -100), 1.0, Color("#ffffff"), "Doc Hazel's Clinic", false, Color("#8a3f33"), "clinic", deco)
	Props.box(Vector3(0.3, 2.4, 0.7), Color("#d63031"), Vector3(283.5, 8.0, -100), a, 0.0)
	Props.box(Vector3(0.3, 0.7, 2.4), Color("#d63031"), Vector3(283.5, 8.0, -100), a, 0.0)
	_shopfront(a, "building-d", Vector3(313, 0, 70), -1.0, Color("#cfd6df"), "Wrench & Wreath Auto Parts", true, Color("#8a3f33"), "garage", deco)
	MapDressing.scatter(a, "res://assets/models/cartoon/kaykit-holiday-bits/wreath.glb", deco[0], 0.3, false, 160.0)
	MapDressing.scatter(a, "res://assets/models/kenney/holiday-kit/tree-decorated-snow.glb", deco[1], 0.3, true, 160.0)
	MapSigns.flush_all()
	_shopfront(a, "building-n", Vector3(313, 0, 100), -1.0, Color("#f6c99b"), "Fire Station", false)
	_shopfront(a, "building-m", Vector3(277, 0, 104), 1.0, Color("#cfe3f4"), "Sheriff's Office", false)
	var truck := Props.kenney("car-kit", "firetruck", 1.6, 0.3)
	if truck:
		a.add_child(truck)
		truck.position = Vector3(302, MapBuilder.height(302, 112), 112)
		truck.rotation.y = -PI * 0.5
		Props.collider_box(Vector3(4.4, 2.4, 2.6), Transform3D(Basis(), truck.position + Vector3(0, 1.2, 0)), a)
	# second gas station
	var gp: Vector3 = MapBuilder.GAS_SPOTS_TODAY[1]   # --- rh1 seat --- today's numbers (rh1_town builds it framed)
	Props.box(Vector3(8, 0.4, 14), Color("#2e86de"), Vector3(gp.x - 2, 5.2, gp.z), a, 1.0)
	for pz in [-4.0, 4.0]:
		Props.box(Vector3(0.4, 5.0, 0.4), Color("#ecf0f1"), Vector3(gp.x - 2, 2.5, gp.z + pz), a, 0.0)
		Props.box(Vector3(0.6, 1.6, 0.9), Color("#2e86de"), Vector3(gp.x - 3.2, 0.8, gp.z + pz), a, 0.0)
		Props.collider_box(Vector3(0.6, 1.6, 0.9), Transform3D(Basis(), Vector3(gp.x - 3.2, 0.8, gp.z + pz)), a)
	MapBuilder._sign(a, Vector3(gp.x + 3.0, 0, gp.z + 9.0), "Snowcap Gas", PI * 0.5, 1.1, 5.4)
	# office towers further up the avenue for density
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for zz in [-140.0, -125.0, 130.0, 150.0, 175.0, 200.0]:
		for side in [-1.0, 1.0]:
			var bx: float = 295.0 + side * 18.0
			var model: String = ["building-a", "building-c", "building-i", "building-skyscraper-a", "building-j", "building-k"][rng.randi() % 6]
			var tint: Color = MapDressing.HOUSE_TINTS[rng.randi() % MapDressing.HOUSE_TINTS.size()]
			if Vector2(bx, zz) in FREED_PLOTS:
				continue  # the arcade hall and the tuning garage stand here now
			var b := Props.kenney("city-kit-commercial", model, MapBuilder.TOWN_SCALE, 1.0, tint)
			if b:
				a.add_child(b)
				b.position = Vector3(bx, MapBuilder.height(bx, zz), zz)
				b.rotation.y = PI * 0.5 * -side
				MapBuilder._box_collider_for(b, a)
	var lamps: Array = []
	var z := -145.0
	while z <= 225.0:
		lamps.append(Vector3(301.5, 0, z))
		lamps.append(Vector3(288.5, 0, z + 12.0))
		z += 26.0
	_lamps(a, lamps)
	Townsfolk.spawn_crowd(a, Rect2(300, -120, 3, 240), 3, 4400)
	Townsfolk.spawn_crowd(a, Rect2(287, -120, 3, 240), 3, 4500)


static func _back_street(root: Node3D) -> void:
	var b := Node3D.new()
	b.name = "GingerbreadLane"
	root.add_child(b)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1212
	var names := ["Gingerbread Bakery", "Rocking Horse Toys", "Marzipan Cafe", "Snow Globe Gifts", "Jolly Barber", "Mittens & More", "Old Town Inn", "Nutmeg Apothecary", "Candle Cottage", "Sweet Sleigh Sweets", "Frosty Books", "Poinsettia Florist"]
	var models := ["building-a", "building-b", "building-c", "building-d", "building-f", "building-h", "building-i", "building-k", "building-l", "building-n"]
	var i := 0
	var x := 112.0
	var dress := Props.vc_begin()
	var wreaths: Array = []
	while x <= 240.0:
		for side in [-1.0, 1.0]:
			var z: float = -46.0 + side * 12.5
			if side > 0.0 and absf(x - 212.0) < 8.0:
				continue
			var m := Props.kenney("city-kit-commercial", models[rng.randi() % models.size()], MapBuilder.TOWN_SCALE, 1.0, MapBuilder.TOWN_TINTS[rng.randi() % MapBuilder.TOWN_TINTS.size()])
			var sz: float = -46.0 + side * 6.8
			var sy := 4.0
			if m:
				b.add_child(m)
				m.position = Vector3(x, MapBuilder.height(x, z), z)
				m.rotation.y = 0.0 if side < 0.0 else PI
				MapBuilder._box_collider_for(m, b)
				# striped awning + wreath; name board flush on the facade above it
				var front := MapBuilder.shopfront_dress(dress, m, -side, MapBuilder.AWNING_COLS[i % MapBuilder.AWNING_COLS.size()], wreaths)
				sz = front - side * 0.12
				sy = 4.75
			MapBuilder._sign(b, Vector3(x, 0, sz), names[i % names.size()], 0.0 if side < 0.0 else PI, 1.0, sy)
			i += 1
		x += 16.0
	Props.vc_commit(dress, b, 0.7, 300.0)
	MapDressing.scatter(b, "res://assets/models/cartoon/kaykit-holiday-bits/wreath.glb", wreaths, 0.3, false, 220.0)
	# light strings zig-zag across the lane on real poles with a visible wire
	MapBuilder._street_festoon(b, 106.0, 246.0, -46.0, 5.4, false)
	MapBuilder._sign(b, Vector3(104, 0, -40), "Gingerbread Lane", PI * 0.5, 1.2)
	Townsfolk.spawn_crowd(b, Rect2(108, -41.5, 136, 2.5), 3, 1313)
	Townsfolk.spawn_crowd(b, Rect2(108, -51.5, 136, 2.5), 3, 1414)


static func _old_town_extras(root: Node3D) -> void:
	MapBuilder._sign(root, Vector3(206, 0, -14), "Town Hall", 0.0, 1.1, 4.4)
	MapBuilder._sign(root, Vector3(206, 0, 14), "Old Town Library", PI, 1.1, 4.4)


# ======================================================================== train station
static func _train_station(root: Node3D) -> void:
	var t := Node3D.new()
	t.name = "TrainStation"
	root.add_child(t)
	var rails: Array = []
	var sleepers: Array = []
	var x := 204.0
	while x <= 338.0:
		for rz in [-121.0, -119.0]:
			rails.append(Transform3D(Basis().scaled(Vector3(4.0, 1, 1)), Vector3(x, MapBuilder.height(x, rz) + 0.15, rz)))
		sleepers.append(Transform3D(Basis(), Vector3(x, MapBuilder.height(x, -120) + 0.05, -120.0)))
		x += 4.0
	var rm := BoxMesh.new()
	rm.size = Vector3(1.0, 0.15, 0.15)
	MapDressing._mm_prim(t, rm, rails, Toon.mat(Color("#6c7a89"), 0.2))
	var sm := BoxMesh.new()
	sm.size = Vector3(0.5, 0.12, 3.4)
	MapDressing._mm_prim(t, sm, sleepers, Toon.mat(Color("#6b4226"), 0.6))
	# station house + platform
	var sp := Vector3(250, 0, -110)
	var y := MapBuilder.height(sp.x, sp.z)
	Props.box(Vector3(16, 4.5, 7), Color("#e8d5b5"), Vector3(sp.x, y + 2.25, sp.z), t)
	Props.prism(Vector3(17, 3, 8), Color("#2e6b4a"), Vector3(sp.x, y + 6.0, sp.z), t, 1.0)
	Props.box(Vector3(30, 0.6, 3.0), Color("#b8b2a7"), Vector3(sp.x, y + 0.3, -116.5), t, 0.5)
	Props.collider_box(Vector3(16, 4.5, 7), Transform3D(Basis(), Vector3(sp.x, y + 2.25, sp.z)), t)
	MapBuilder.string_lights(t, [[Vector3(sp.x - 8, y + 4.3, sp.z - 3.7), Vector3(sp.x + 8, y + 4.3, sp.z - 3.7)]], 0.35)
	if MapBuilder.framed == "":   # --- rh1 seat --- re-housed: the new map's place sign (scripts/fronts/place_signs.gd) names it
		MapBuilder._sign(t, Vector3(sp.x, 0, sp.z - 6.0), "Old Town Station", 0.0, 1.3, 5.5)
	# a festive train waiting at the platform
	var cars := ["train-locomotive", "train-tender", "train-wagon", "train-wagon-logs", "train-wagon"]
	var cx := 262.0
	for c in cars:
		var m := Props.kenney("holiday-kit", c, 5.5, 0.6)
		if m:
			t.add_child(m)
			m.position = Vector3(cx, MapBuilder.height(cx, -120) + 0.2, -120.0)
			m.rotation.y = PI * 0.5
			var ab := MapBuilder._world_aabb(m)
			Props.collider_box(ab.size * 0.9, Transform3D(Basis(), ab.get_center()), t)
			cx -= maxf(ab.size.x, 5.0) + 0.5


# ======================================================================== North Pole Lodge
static func _north_pole(root: Node3D) -> void:
	var n := Node3D.new()
	n.name = "NorthPoleLodge"
	root.add_child(n)
	var c := Vector3(-150, 0, -296)
	var y := MapBuilder.height(c.x, c.z)
	# Santa's lodge: a giant storybook cottage (Tiny Treats, CC0), porch toward the road
	var lodge := Props.load_static("res://assets/models/cartoon/tinytreats-homely-house/house.glb", 2.4, 1.0)
	if lodge:
		n.add_child(lodge)
		lodge.position = Vector3(c.x, y, c.z - 6.0)
		MapBuilder._box_collider_for(lodge, n)
		Props.set_vis_range(lodge, 600.0)
		var ab := MapBuilder._world_aabb(lodge)
		var segs: Array = []
		for k in 3:
			var yy := ab.position.y + ab.size.y * (0.22 + k * 0.12)
			segs.append([Vector3(ab.position.x + 0.8, yy, lodge.position.z + 5.2), Vector3(ab.end.x - 0.8, yy, lodge.position.z + 5.2)])
		MapBuilder.string_lights(n, segs, 0.25, 0.5)
	else:
		Props.box(Vector3(20, 7, 12), Color("#9b4d3b"), Vector3(c.x, y + 3.5, c.z), n)
		Props.collider_box(Vector3(20, 7, 12), Transform3D(Basis(), Vector3(c.x, y + 3.5, c.z)), n)
	var tree := Props.kenney("holiday-kit", "tree-decorated-snow", 4.5)
	if tree:
		n.add_child(tree)
		tree.position = Vector3(c.x - 18, y, c.z + 10)
	var tl := OmniLight3D.new()
	tl.position = Vector3(c.x - 18, y + 5, c.z + 10)
	tl.light_color = Color("#ffcf8a")
	tl.light_energy = 2.0
	tl.omni_range = 16.0
	tl.add_to_group("night_light")
	n.add_child(tl)
	for i in 5:
		var r := Props.kenney("holiday-kit", "reindeer", 2.2)
		if r:
			n.add_child(r)
			r.position = Vector3(c.x + 14 + (i % 3) * 3.0, y, c.z + 10 + (i / 3) * 4.0)
			r.rotation.y = 0.4 * i
	var sled := Props.kenney("holiday-kit", "sled-long", 4.0)
	if sled:
		n.add_child(sled)
		sled.position = Vector3(c.x + 14, y, c.z + 20)
	for i in 8:
		var cc := Props.kenney("holiday-kit", "candy-cane-red" if i % 2 == 0 else "candy-cane-green", 2.6)
		if cc:
			n.add_child(cc)
			cc.position = Vector3(c.x - 3.5 + (i % 2) * 7.0, y, c.z + 9 + (i / 2) * 4.0)
	for i in 6:
		var pr := Props.load_model("res://assets/models/props/gift_pile.glb", 1.5, 0.2)
		if pr:
			n.add_child(pr)
			pr.position = Vector3(c.x - 16 + (i % 3) * 1.6, y, c.z + 14 + (i / 3) * 1.6)
	if not MapPlan.on():   # --- rh2 seat --- the new map's place sign (scripts/fronts/place_signs.gd) replaces it
		MapBuilder._sign(n, Vector3(c.x, 0, c.z + 26), "North Pole Lodge", 0.0, 1.6, 3.0)
	# Santa
	var santa := Node3D.new()
	santa.name = "Santa"
	n.add_child(santa)
	santa.position = Vector3(c.x + 4, y, c.z + 9)
	var rig := CharacterRig.new()
	rig.rotation.y = PI
	santa.add_child(rig)
	rig.build({"body": 0, "skin": "#f6c9a2", "hair": "short", "hair_color": "#f4f4f4", "eye_color": "#2b3a8c", "top": "tee_overalls", "shirt": "#c0392b", "pants": "#c0392b", "shoes": "#2d3436", "hat": "santa", "hat_color": "#c0392b", "facial": "beard_full", "glasses": true, "scarf": false})
	rig.scale = Vector3.ONE * 1.25
	var lbl: Label3D = preload("res://scripts/ui/ui_kit.gd").label3d("Santa", 0.19, 18.0)   # --- art seat --- the kit's world label
	lbl.position = Vector3(0, 2.4, 0)
	santa.add_child(lbl)
	Interactable.make(n, santa.global_position + Vector3(0, 0.8, 0) if santa.is_inside_tree() else Vector3(c.x + 4, y + 0.8, c.z + 9), 3.2,
		func(_p: Node) -> String: return "E: Tell Santa your Christmas wish (daily present!)",
		func(_p: Node) -> void:
			rig.play_emote("wave")
			Game.request("santa_gift"), "Talk_Santa")
	Townsfolk.spawn_crowd(n, Rect2(c.x - 14, c.z + 8, 28, 14), 3, 7700)


# ======================================================================== Sled Hill
static func _sled_hill(root: Node3D) -> void:
	var s := Node3D.new()
	s.name = "SledHill"
	root.add_child(s)
	var top := Vector3(MapBuilder.SLED_HILL.x, 0, MapBuilder.SLED_HILL.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6060
	for i in 8:
		var a := rng.randf() * TAU
		var d := rng.randf_range(10.0, 40.0)
		var p := top + Vector3(cos(a) * d, 0, sin(a) * d)
		var sl := Props.kenney("holiday-kit", "sled", 2.6)
		if sl:
			s.add_child(sl)
			sl.position = Vector3(p.x, MapBuilder.height(p.x, p.z), p.z)
			sl.rotation.y = a
	var cab := Vector3(-222, 0, 262)
	MapDressing._barn(s, cab, PI * 0.5, Color("#a86b3c"), Color("#5b3a22"), Vector3(7, 4, 7))
	MapBuilder._sign(s, cab + Vector3(6, 0, -8), "Sled Hill\nride a sled from the top!", PI * 0.5, 1.1)
	Interactable.make(s, Vector3(cab.x + 5, MapBuilder.height(cab.x + 5, cab.z) + 0.8, cab.z), 3.5,
		func(_p: Node) -> String: return "E: Pull all the sleds back up the hill",
		func(_p: Node) -> void: Game.request("sleds_up"), "SledsUp")
	var flag := Props.box(Vector3(0.2, 6, 0.2), Color("#ecf0f1"), Vector3(top.x, MapBuilder.height(top.x, top.z) + 3, top.z), s, 0.0)
	Props.box(Vector3(0.1, 1.2, 2.0), Color("#e74c3c"), flag.position + Vector3(0, 2.4, 1.0), s, 0.0)
	for i in 3:
		var sm := Props.load_model("res://assets/models/props/snowman_cartoon.glb", 1.4, 0.3)
		if sm:
			s.add_child(sm)
			var p2 := cab + Vector3(-6 - i * 3.0, 0, 8)
			sm.position = Vector3(p2.x, MapBuilder.height(p2.x, p2.z), p2.z)
	Townsfolk.spawn_crowd(s, Rect2(top.x - 30, top.z - 30, 60, 60), 4, 6100)


# ======================================================================== lumber mill, campground, windmills
static func _lumber_mill(root: Node3D) -> void:
	var m := Node3D.new()
	m.name = "LumberMill"
	root.add_child(m)
	var c := Vector3(321, 0, 234)   # east of East Avenue (at x 300 the mill and its log stacks stood in the road)
	MapDressing._barn(m, c, -PI * 0.5, Color("#8c96a3"), Color("#4b545e"), Vector3(14, 7, 18))
	var logs: Array = []
	for i in 12:
		logs.append(MapDressing._xf(c.x - 18 + (i % 4) * 3.5, c.z - 12 + (i / 4) * 5.0, 0.0, 4.0))
	MapDressing.scatter(m, K + "nature-kit/log_stackLarge.glb", logs, 1.0, true, 300.0)
	var stumps: Array = []
	for i in 14:
		stumps.append(MapDressing._xf(c.x + 14 + (i % 5) * 3.0, c.z - 10 + (i / 5) * 4.0, i * 0.7, 4.0))
	MapDressing.scatter(m, K + "nature-kit/stump_squareDetailed.glb", stumps, 1.0, false, 250.0)
	var tf := Props.kenney("car-kit", "truck-flat", 1.6, 0.5)
	if tf:
		m.add_child(tf)
		tf.position = Vector3(c.x - 8, MapBuilder.height(c.x - 8, c.z + 14), c.z + 14)
		Props.collider_box(Vector3(2.4, 2.2, 5.2), Transform3D(Basis(), tf.position + Vector3(0, 1.1, 0)), m)
	if not MapPlan.on():   # --- rh2 seat --- the new map's place sign (scripts/fronts/place_signs.gd) replaces it
		MapBuilder._sign(m, c + Vector3(-12, 0, 12), "Timberline Lumber Mill", -PI * 0.5, 1.2)


static func _campground(root: Node3D) -> void:
	var cg := Node3D.new()
	cg.name = "Campground"
	root.add_child(cg)
	var c := Vector3(205, 0, -298)
	for i in 4:
		var a := float(i) / 4.0 * TAU
		MapDressing._barn(cg, c + Vector3(cos(a) * 16.0, 0, sin(a) * 16.0), -a + PI * 0.5, Color("#a86b3c"), Color("#2e6b4a"), Vector3(5, 3.2, 6))
	var fire := Props.kenney("nature-kit", "campfire_logs", 3.0, 0.2)
	if fire:
		cg.add_child(fire)
		fire.position = Vector3(c.x, MapBuilder.height(c.x, c.z), c.z)
		var fl := OmniLight3D.new()
		fl.light_color = Color(1.0, 0.6, 0.3)
		fl.light_energy = 2.2
		fl.omni_range = 10.0
		fl.position = Vector3(0, 0.8, 0)
		fl.add_to_group("always_light")
		fire.add_child(fl)
	var logs: Array = []
	for i in 6:
		var a := float(i) / 6.0 * TAU
		logs.append(MapDressing._xf(c.x + cos(a) * 4.0, c.z + sin(a) * 4.0, a, 4.0))
	MapDressing.scatter(cg, K + "nature-kit/log_large.glb", logs, 1.0, false, 250.0)
	if not MapPlan.on():   # --- rh2 seat --- the new map's place sign (scripts/fronts/place_signs.gd) replaces it
		MapBuilder._sign(cg, c + Vector3(0, 0, 24), "Frostfire Campground", 0.0, 1.2)
	Townsfolk.spawn_crowd(cg, Rect2(c.x - 10, c.z - 10, 20, 20), 3, 8800)


static func _windmills(root: Node3D) -> void:
	for p in [Vector2(-345, -60), Vector2(-345, 60), Vector2(120, -345), Vector2(-120, 345), Vector2(345, -250)]:
		var w := Node3D.new()
		w.name = "Windmill"
		root.add_child(w)
		var y := MapBuilder.height(p.x, p.y)
		w.position = Vector3(p.x, y, p.y)
		w.rotation.y = atan2(-p.x, -p.y)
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


static func _rural_houses(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3131
	var r := Node3D.new()
	r.name = "RuralHouses"
	root.add_child(r)
	for z in [-250.0, -200.0, -150.0, -95.0, 70.0, 120.0, 170.0, 215.0]:
		var side := 1.0 if int(z) % 2 == 0 else -1.0
		MapDressing._house(r, rng, Vector3(-150.0 + side * 18.0, 0, z), -side * PI * 0.5, rng.randf() < 0.6)
	for z in [130.0, 160.0, 190.0]:
		MapDressing._house(r, rng, Vector3(318.0, 0, z), -PI * 0.5, rng.randf() < 0.6)
