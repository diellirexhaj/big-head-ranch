extends RefCounted
## --- rh1 seat --- the town's places of today's map (Old Town, New Evergreen) re-housed on the new map
## (docs/full/MAP_PLAN.md section 5). On the new map today's old builders (MapExpansion, MapDressing, MapDense)
## do not run; this builds each re-housed place with its OLD builder in today's numbers inside one node, with
## MapBuilder.framed on (height() = the frame's floor 0), then moves the node onto the place's pad
## (MapPlan.rehouse_xf). The town shops of MapBuilder.TOWN_BUILDINGS go through MapBuilder._build_rehoused_shops,
## the seats' halls (casino, arcade ...) move themselves. Loaded by path from MapBuilder.build (no class name).
## Without --newmap nothing here runs.


## Will: build every re-housed town place that has no builder of its own on the new map.
static func build(root: Node3D) -> void:
	if not MapPlan.on() or Settings.cl_yard:
		return
	_place(root, "market", func(f: Node3D) -> void:
		MapExpansion._shopfront(f, "building-e", Vector3(313, 0, -70), -1.0, Color("#d4ecd9"), "FreshMart Supermarket", true)
		# a supermarket is wider than one shop: two lower wings either side, set back a little, in the same green
		for wz: float in [-81.5, -58.5]:
			var wb := Props.kenney("city-kit-commercial", "building-e", MapBuilder.TOWN_SCALE, 1.0, Color("#c4e2cc"))   # the same low front
			if wb:
				f.add_child(wb)
				wb.position = Vector3(315.5, 0, wz)
				wb.rotation.y = -PI * 0.5
				MapBuilder._box_collider_for(wb, f))
	# East Avenue's service shops (MapExpansion._east_avenue): a front built out to the pavement, wreaths, little trees
	_place(root, "realty", func(f: Node3D) -> void:
		var deco: Array = [[], []]
		MapExpansion._shopfront(f, "building-c", Vector3(277, 0, -70), 1.0, Color("#f7ebc4"), "Snowdrift Realty", false, Color("#8a3f33"), "realty", deco)
		_deco(f, deco))
	_place(root, "clinic", func(f: Node3D) -> void:
		var deco: Array = [[], []]
		MapExpansion._shopfront(f, "building-b", Vector3(277, 0, -100), 1.0, Color("#ffffff"), "Doc Hazel's Clinic", false, Color("#8a3f33"), "clinic", deco)
		Props.box(Vector3(0.3, 2.4, 0.7), Color("#d63031"), Vector3(283.5, 8.0, -100), f, 0.0)
		Props.box(Vector3(0.3, 0.7, 2.4), Color("#d63031"), Vector3(283.5, 8.0, -100), f, 0.0)
		_deco(f, deco))
	_place(root, "garage", func(f: Node3D) -> void:
		var deco: Array = [[], []]
		MapExpansion._shopfront(f, "building-d", Vector3(313, 0, 70), -1.0, Color("#cfd6df"), "Wrench & Wreath Auto Parts", true, Color("#8a3f33"), "garage", deco)
		_deco(f, deco))
	_place(root, "gas", func(f: Node3D) -> void:
		MapBuilder._gas_station(f))
	_place(root, "gas2", func(f: Node3D) -> void:
		var gp: Vector3 = MapBuilder.GAS_SPOTS_TODAY[1]   # the second station's canopy and pumps (MapExpansion._east_avenue)
		Props.box(Vector3(8, 0.4, 14), Color("#2e86de"), Vector3(gp.x - 2, 5.2, gp.z), f, 1.0)
		for pz: float in [-4.0, 4.0]:
			Props.box(Vector3(0.4, 5.0, 0.4), Color("#ecf0f1"), Vector3(gp.x - 2, 2.5, gp.z + pz), f, 0.0)
			Props.box(Vector3(0.6, 1.6, 0.9), Color("#2e86de"), Vector3(gp.x - 3.2, 0.8, gp.z + pz), f, 0.0)
			Props.collider_box(Vector3(0.6, 1.6, 0.9), Transform3D(Basis(), Vector3(gp.x - 3.2, 0.8, gp.z + pz)), f)
		pass)   # (its name: the new map's pylon, place_signs.gd)
	# Tumbletop Toys: today the pink East Avenue front (its pavement front is drawn by the "casino" storefront style)
	_place(root, "toys", func(f: Node3D) -> void:
		var deco: Array = [[], []]
		var b := MapExpansion._shopfront(f, "building-h", Vector3(313, 0, -100), -1.0, Color("#f2c9d3"), "Tumbletop Toys", true, Color("#8a3f33"), "casino", deco)
		if b:
			var aabb := MapBuilder._world_aabb(b)
			var segs: Array = []
			for k in 2:
				var y := aabb.end.y - 1.4 - k * 1.3
				segs.append([Vector3(aabb.position.x - 0.3, y, aabb.position.z), Vector3(aabb.position.x - 0.3, y, aabb.end.z)])
			MapBuilder.string_lights(f, segs, 0.1, 0.45)
		_deco(f, deco))
	# The Mitten Cup: the empty Main Street front today's coffee house uses (MapBuilder._build_town filler), its door,
	# board and chalkboard come from StoreInteriors._build_fronts into this frame
	_place(root, "coffee", func(f: Node3D) -> void:
		var dress := Props.vc_begin()
		var wreaths: Array = []
		var fb := Props.kenney("city-kit-commercial", "building-b", MapBuilder.TOWN_SCALE, 1.0, MapBuilder.TOWN_TINTS[4 % MapBuilder.TOWN_TINTS.size()])
		if fb:
			f.add_child(fb)
			fb.position = Vector3(206, 0, 21.5)
			fb.rotation.y = PI
			MapBuilder._box_collider_for(fb, f)
			MapBuilder.shopfront_dress(dress, fb, -1.0, MapBuilder.AWNING_COLS[0], wreaths)
		Props.vc_commit(dress, f, 0.7, 300.0)
		MapDressing.scatter(f, "res://assets/models/cartoon/kaykit-holiday-bits/wreath.glb", wreaths, 0.3, false, 220.0))
	# Marshmallow Motel: today a MapDense filler business found by search; here three rooms blocks round a front
	_place(root, "hotel", func(f: Node3D) -> void:
		for i in 3:
			var hb := Props.kenney("city-kit-commercial", ["building-e", "building-c", "building-e"][i], MapBuilder.TOWN_SCALE, 1.0, [Color("#f6d7e3"), Color("#fbe9d0"), Color("#f6d7e3")][i])   # low blocks: a motel, not towers
			if hb:
				f.add_child(hb)
				hb.position = Vector3(-14.0 + 14.0 * i, 0, -2.0 if i == 1 else 0.0)
				MapBuilder._box_collider_for(hb, f)
		MapBuilder._lamp(f, Vector3(-7, 0.001, 9.5), Color("#ffcf7a"))
		MapBuilder._lamp(f, Vector3(7, 0.001, 9.5), Color("#ffcf7a")))
	# City Hall & Sheriff: today's Sheriff's Office on East Avenue with a town hall beside it, both looking east
	_place(root, "cityhall", func(f: Node3D) -> void:
		MapExpansion._shopfront(f, "building-m", Vector3(277, 0, 104), 1.0, Color("#cfe3f4"), "Sheriff's Office", false)
		MapExpansion._shopfront(f, "building-j", Vector3(277, 0, 121), 1.0, Color("#efe2c4"), "City Hall", false, Color("#3f4f7a")))
	# Old Town's chapel and water tower (MapDressing), the Christmas market round the town square (MapBuilder + MapDressing)
	_place(root, "chapel", func(f: Node3D) -> void:
		MapDressing._chapel(f))
	_place(root, "watertower", func(f: Node3D) -> void:
		MapDressing._water_tower(f))
	_place(root, "xmasmarket", func(f: Node3D) -> void:
		MapDressing._xmas_market(f)
		var mt := Props.kenney("holiday-kit", "tree-decorated-snow", 2.6)   # the stalls' ring looks at a tree of its own
		if mt:
			f.add_child(mt)
			mt.position = MapBuilder.PLAZA_TODAY + Vector3(0, MapBuilder.height(176, 50), 8))
	_town_square(root)
	_gift_houses(root)
	# MapDense's landmarks (found by a search today): built round their own origin, front to +z
	_place(root, "radio", func(f: Node3D) -> void:
		MapDense._radio_station(f, Vector2.ZERO, Vector3(0, MapBuilder.height(0, 0), 0)))
	_place(root, "funfair", func(f: Node3D) -> void:
		MapDense._fun_fair(f, Vector2.ZERO, Vector3(0, MapBuilder.height(0, 0), 0)))
	_place(root, "snowmanpark", func(f: Node3D) -> void:
		MapDense._snowman_park(f, Vector2.ZERO, Vector3(0, MapBuilder.height(0, 0), 0)))
	_place(root, "toyworks", func(f: Node3D) -> void:
		MapDense._toy_workshop(f, Vector2.ZERO, Vector3(0, MapBuilder.height(0, 0), 0)))
	MapDense.pois.clear()   # today's map-screen rows of those landmarks: the plan names them on the new map
	# Old Town Library (today only a board on a Main Street front) and the station with its platform, rails and train
	_place(root, "library", func(f: Node3D) -> void:
		var lb := Props.kenney("city-kit-commercial", "building-c", MapBuilder.TOWN_SCALE * 1.1, 1.0, Color("#e9dcc4"))
		if lb:
			f.add_child(lb)
			MapBuilder._box_collider_for(lb, f)
			var ab := MapBuilder._world_aabb(lb)
			MapExpansion._door_front(f, Vector3(0, 0, ab.end.z), 0.0, Color("#3f5a7a"))   # face_x 0: the door looks +z
			MapBuilder._sign(f, Vector3(0, 0.001, ab.end.z + 0.12), "Old Town Library", 0.0, MapBuilder._fit_sign_scale("Old Town Library", ab.size.x * 0.9, 1.6), 4.4))
	_place(root, "station", func(f: Node3D) -> void:
		MapExpansion._train_station(f)
		# the street side: today the house showed the platform a blank back wall; a door and the station's name there
		MapExpansion._door_front(f, Vector3(250, 0, -106.5), 0.0, Color("#2e6b4a")))   # (its name: the new map's station sign, place_signs.gd)
	# Windmill Green (HomesExt): the park's own pieces, its pines scattered in its frame
	_place(root, "windmillgreen", func(f: Node3D) -> void:
		HomesTown._pines = []
		HomesTown._park(f)
		MapDressing.scatter(f, MapDressing.PP, HomesTown._pines, 1.0, true, 300.0)
		HomesTown._pines = [])


## The town square (MapBuilder._town_square: paving, the big tree with its lights, benches, gifts, snowmen) on the
## plan's Old Town Plaza round MapBuilder.PLAZA, turned as today (Main Street on its north side); the tree drop-off
## board stands by MapBuilder.TREE_DROP (the map seat's spot at the Christmas Market).
static func _town_square(root: Node3D) -> void:
	if MapBuilder.PLAZA == MapBuilder.PLAZA_TODAY:
		return
	var f := Node3D.new()
	f.name = "PlanPlace_plaza"
	root.add_child(f)
	var plaza := MapBuilder.PLAZA
	var drop := MapBuilder.TREE_DROP
	MapBuilder.PLAZA = MapBuilder.PLAZA_TODAY
	MapBuilder._town_square(f, false)   # its drop-off board is put up below, at the real drop-off
	MapBuilder.PLAZA = plaza
	f.position = plaza - MapBuilder.PLAZA_TODAY
	var dw := Node3D.new()
	dw.name = "PlanPlace_treedrop"
	root.add_child(dw)
	var lf: Array = MapPlan.lot(String(MapPlan.place("xmasmarket").get("lot", ""))).get("face", [0.0, 1.0])
	var side := Vector3(-float(lf[1]), 0.0, float(lf[0]))
	MapBuilder._sign(dw, drop + side * 6.0 + Vector3(0, 0.001, 0), "Town Square\nTree drop-off", atan2(float(lf[0]), float(lf[1])), 1.0)
	print("[rehouse] plaza: the town square at %s, tree drop-off at %s" % [str(plaza.snappedf(0.1)), str(drop.snappedf(0.1))])


## The gift run's five houses: the plan leaves their lots (use "place:gift1".."gift5") empty for this builder; today's
## suburban models (MapBuilder._build_town) stand in the middle of each lot's building box, front door to the street.
static func _gift_houses(root: Node3D) -> void:
	var htypes := ["building-type-a", "building-type-d", "building-type-h", "building-type-i", "building-type-t"]
	for i in 5:
		var id := "gift%d" % (i + 1)
		if MapPlan.place(id).is_empty():
			continue
		var f := Node3D.new()
		f.name = "PlanPlace_" + id
		root.add_child(f)
		var hb := Props.kenney("city-kit-suburban", htypes[i], MapBuilder.TOWN_SCALE)
		if hb:
			f.add_child(hb)
			MapBuilder._box_collider_for(hb, f)   # read back at the origin, then the whole house moves onto its lot
		f.transform = MapPlan.anchor(id)


## Wreaths and little door trees of the East Avenue fronts (as MapExpansion._east_avenue scatters them).
static func _deco(f: Node3D, deco: Array) -> void:
	MapDressing.scatter(f, "res://assets/models/cartoon/kaykit-holiday-bits/wreath.glb", deco[0], 0.3, false, 160.0)
	MapDressing.scatter(f, "res://assets/models/kenney/holiday-kit/tree-decorated-snow.glb", deco[1], 0.3, true, 160.0)


## Will: build one place with `fn` (it gets the frame node; today's numbers, floor 0) and move it onto its pad.
## Callers may assume: nothing happens for a place that is not re-housed; returns the frame or null.
static func _place(root: Node3D, id: String, fn: Callable) -> Node3D:
	if not MapPlan.rehoused(id):
		return null
	var f := Node3D.new()
	f.name = "PlanPlace_" + id
	root.add_child(f)
	MapBuilder.framed = id
	var spots := MapBuilder.SHOP_SPOTS
	var plaza := [MapBuilder.PLAZA, MapBuilder.TREE_DROP]
	MapBuilder.SHOP_SPOTS = MapBuilder.SHOP_SPOTS_TODAY.duplicate(true)   # old builders read their spots in today's numbers
	MapBuilder.PLAZA = MapBuilder.PLAZA_TODAY
	MapBuilder.TREE_DROP = MapBuilder.TREE_DROP_TODAY
	fn.call(f)
	MapSigns.flush_all()   # signs and dress collected for this place: in its own batch, under its own frame
	MapBuilder.SHOP_SPOTS = spots
	MapBuilder.PLAZA = plaza[0]
	MapBuilder.TREE_DROP = plaza[1]
	MapBuilder.framed = ""
	f.transform = MapPlan.rehouse_xf(id)
	print("[rehouse] %s built on its pad at %s (door %s)" % [id, str(f.position.snappedf(0.1)), str(MapPlan.door(id).snappedf(0.1))])
	return f
