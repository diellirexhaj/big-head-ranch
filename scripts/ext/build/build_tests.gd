class_name BuildTests
extends RefCounted
## Build seat: rule checks for the unit tests (BuildExt.selftest). A list of failure texts, empty = all good.
## Covers: slot keys, snapping, land, support, taking down, cost and refund, the piece limit, bad requests,
## fence lines, doors, building sites and what finished structures do, the save file (round trip, rubbish,
## a save from before building existed) and the size of what travels to a late joiner.

static var _f: Array = []


static func _ok(cond: bool, what: String) -> void:
	if not cond:
		_f.append(what)


## North-west cell of a free block of ranch land, nx cells wide and nz deep (nz = nx when left out): every
## cell may take a foundation and no tree, stump, rock or decoration is in the way anywhere on it.
static func free_block(nx: int, nz: int = -1) -> Vector2i:
	if nz < 0:
		nz = nx
	var c := BuildDefs.CELL
	var a := RanchSpots.AREA.grow(16.0)       # the old ranch and the parcels round it
	for iz in range(int(ceil(a.position.y / c)), int(floor(a.end.y / c)) - nz):
		for ix in range(int(ceil(a.position.x / c)), int(floor(a.end.x / c)) - nx):
			if BuildRules.obstacle_reason(Rect2(float(ix) * c, float(iz) * c, float(nx) * c, float(nz) * c).grow(0.3), 0) != "":
				continue
			var good := true
			for i in nx:
				for j in nz:
					if good and BuildRules.land_reason(BuildDefs.DECK, 0, ix + i, iz + j) != "":
						good = false
			# the corners and edges of its rim must be land too (fences and pillars stand there)
			for i in nx + 1:
				for j in nz + 1:
					if good and BuildRules.land_reason(BuildDefs.CORNER, 0, ix + i, iz + j) != "":
						good = false
			if good:
				return Vector2i(ix, iz)
	return Vector2i(9999, 9999)


static func _put(type: int, cls: int, l: int, ix: int, iz: int, look: int = 1) -> void:
	BuildExt.handle(77, "build_put", [type, cls, l, ix, iz, 0, look, 0])


static func _has(cls: int, l: int, ix: int, iz: int) -> bool:
	return BuildExt.pieces.has(BuildRules.key(cls, l, ix, iz))


static func run() -> Array:
	_f = []
	var keep := {"p": BuildExt.pieces, "o": BuildExt.open, "s": BuildExt.sites, "n": BuildExt.next_site, "wd": BuildExt.well_day, "wu": BuildExt.well_used,
		"wallet": Game.wallet, "inv": Game.inventory.duplicate(true), "plots": Game.plots.duplicate(true), "xp": Game.xp,
		"dirty": Game._dirty.duplicate(true), "hub": BuildExt.hub, "animals": Game.animals.duplicate(true), "next_animal": Game.next_animal_id,
		"decor": Game.buildings.duplicate(true), "phases": LandExt.phases.duplicate(), "lhits": LandExt.hits.duplicate(), "falls": LandExt.falls.duplicate(),
		"free": BuildExt.free_reach}
	BuildExt.hub = null
	BuildExt._quiet = true
	BuildExt.free_reach = false
	BuildExt.apply_state({})
	Game.buildings = []
	Game.wallet = 10000000
	Game.inventory["wood"] = 5000
	Game.inventory["stone"] = 5000
	_keys()
	# the tests build on NEW land: the first parcel of the land seat, cleared for the test (wild land is not
	# ranch land before, and is afterwards - that is checked too)
	if LandExt.phases.size() != LandPlan.count():
		LandExt.reset()
	var pr := LandPlan.rect(0)
	var mid := BuildRules.cell_of(pr.get_center().x, pr.get_center().y)
	_ok(BuildRules.can_place(BuildExt.pieces, [], BuildDefs.FLOOR, BuildDefs.DECK, 0, mid.x, mid.y) == "Only on your ranch land.", "a foundation may be placed on wild land that is not cleared")
	LandExt.phases[0] = LandExt.GONE.repeat(LandPlan.items(0).size())
	LandExt._claimed_cache = []
	_ok(BuildRules.land_reason(BuildDefs.DECK, 0, mid.x, mid.y) == "", "cleared land is not ranch land for building: " + BuildRules.land_reason(BuildDefs.DECK, 0, mid.x, mid.y))
	var o := free_block(5, 4)
	_ok(o.x < 9999, "no free 5 x 4 block of ranch land to test on")
	if o.x < 9999:
		var here := Vector3((float(o.x) + 2.5) * BuildDefs.CELL, BuildRules.base_y(), (float(o.y) + 2.0) * BuildDefs.CELL)
		for peer: int in [77, 78, 79]:
			BuildExt._test_pos[peer] = here
		_land(o)
		_things(o)
		_support(o)
		_cost(o)
		_requests(o)
		_fences(o)
		_sites(o)
		_reach(o, here)
		_hooks()
		_saves(o)
	BuildExt._test_pos = {}
	BuildExt.free_reach = keep.free
	LandExt.phases = keep.phases
	LandExt.hits = keep.lhits
	LandExt.falls = keep.falls
	LandExt._claimed_cache = []
	Game.buildings = keep.decor
	BuildExt._quiet = false
	BuildExt.pieces = keep.p
	BuildExt.open = keep.o
	BuildExt.sites = keep.s
	BuildExt.next_site = keep.n
	BuildExt.well_day = keep.wd
	BuildExt.well_used = keep.wu
	BuildExt.hub = keep.hub
	Game.wallet = keep.wallet
	Game.inventory = keep.inv
	Game.plots = keep.plots
	Game.xp = keep.xp
	Game.animals = keep.animals
	Game.next_animal_id = keep.next_animal
	Game._dirty = keep.dirty
	return _f


static func _keys() -> void:
	for cls in 5:
		for l in 4:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(-89, 19), Vector2i(1022, -1023), Vector2i(-1, -1)]:
				var k := BuildRules.key(cls, l, c.x, c.y)
				_ok(BuildRules.k_cls(k) == cls and BuildRules.k_l(k) == l and BuildRules.k_ix(k) == c.x and BuildRules.k_iz(k) == c.y, "slot key does not come back apart (%d %d %s)" % [cls, l, c])
				var v := BuildRules.val(BuildDefs.GATE, 3, 2, 7)
				var p := BuildRules.pack(k, v)
				_ok(BuildRules.packed_key(p) == k and BuildRules.packed_val(p) == v, "packed piece does not come back apart")
				_ok(float(p) == float(int(float(p))) and int(float(p)) == p, "a packed piece does not survive a JSON number")
	var v2 := BuildRules.val(BuildDefs.WALL_DOOR, 1, 2, 5)
	_ok(BuildRules.v_type(v2) == BuildDefs.WALL_DOOR and BuildRules.v_rot(v2) == 1 and BuildRules.v_look(v2) == 2 and BuildRules.v_paint(v2) == 5, "piece value does not come back apart")
	# snapping: a point in a cell picks that cell, its nearest edge and its nearest corner
	var c := BuildDefs.CELL
	_ok(BuildRules.cell_of(-0.1, 3.1) == Vector2i(-1, 1), "cell under a point is wrong")
	_ok(BuildRules.corner_of(c * 2.4, -c * 0.6) == Vector2i(2, -1), "nearest corner is wrong")
	_ok(BuildRules.edge_near(c * 0.5, 0.2) == [BuildDefs.EDGE_X, 0, 0], "nearest edge (north) is wrong")
	_ok(BuildRules.edge_near(c * 0.5, c - 0.2) == [BuildDefs.EDGE_X, 0, 1], "nearest edge (south) is wrong")
	_ok(BuildRules.edge_near(0.2, c * 0.5) == [BuildDefs.EDGE_Z, 0, 0], "nearest edge (west) is wrong")
	_ok(BuildRules.edge_near(-0.2, c * 0.5) == [BuildDefs.EDGE_Z, 0, 0], "the same edge is not found from the other side")
	# both cells of an edge agree on where it is
	var ex := BuildRules.slot_pos(BuildRules.key(BuildDefs.EDGE_X, 1, 2, 3))
	_ok(ex.is_equal_approx(Vector3(c * 2.5, BuildRules.level_y(1), c * 3.0)), "edge position is wrong")
	_ok(absf(BuildRules.base_y() - MapBuilder.height(RanchSpots.SPAWN.x, RanchSpots.SPAWN.z)) < 0.3, "the build grid is not at yard height")


static func _land(o: Vector2i) -> void:
	var P := BuildExt.pieces
	_ok(BuildRules.can_place(P, [], BuildDefs.FLOOR, BuildDefs.DECK, 0, 0, 0) == "Only on your ranch land.", "a foundation may be placed in town")
	var pen: Rect2 = RanchSpots.PENS["cow"]
	var pc := BuildRules.cell_of(pen.get_center().x, pen.get_center().y)
	_ok(BuildRules.can_place(P, [], BuildDefs.FLOOR, BuildDefs.DECK, 0, pc.x, pc.y).begins_with("Keep"), "a foundation may be placed in the cow pen")
	var hc := BuildRules.cell_of(RanchSpots.HOUSE.x, RanchSpots.HOUSE.z)
	_ok(BuildRules.can_place(P, [], BuildDefs.FENCE, BuildDefs.EDGE_X, 0, hc.x, hc.y) != "", "a fence may run through the farmhouse")
	_ok(BuildRules.can_place(P, [], BuildDefs.FLOOR, BuildDefs.DECK, 0, o.x, o.y) == "", "a foundation is refused on free ranch land")
	_ok(BuildRules.can_place_site(P, [], "shed", 0, 0, 0) != "", "a shed may be marked out in town")
	# asking the host: nothing is built off the ranch
	_put(BuildDefs.FLOOR, BuildDefs.DECK, 0, 0, 0)
	_put(BuildDefs.FLOOR, BuildDefs.DECK, 0, pc.x, pc.y)
	BuildExt.handle(77, "build_site", [0, 0, 0, 0])
	_ok(BuildExt.pieces.is_empty() and BuildExt.sites.is_empty(), "the host built something off the ranch land")


static func _support(o: Vector2i) -> void:
	BuildExt.apply_state({})
	var P := BuildExt.pieces
	var D := BuildDefs.DECK
	var EX := BuildDefs.EDGE_X
	var EZ := BuildDefs.EDGE_Z
	var x := o.x
	var z := o.y
	_ok(BuildRules.can_place(P, [], BuildDefs.WALL, EX, 0, x, z) != "", "a wall stands without a floor")
	_ok(BuildRules.can_place(P, [], BuildDefs.FLOOR, D, 1, x, z) != "", "a floor hangs in the air")
	_ok(BuildRules.can_place(P, [], BuildDefs.ROOF, D, 0, x, z) != "", "a roof lies on the ground")
	_ok(BuildRules.can_place(P, [], BuildDefs.STAIRS, BuildDefs.ROOM, 0, x, z) != "", "stairs stand without a floor")
	_ok(BuildRules.can_place(P, [], BuildDefs.FENCE, EX, 1, x, z) != "", "a fence on the first storey")
	_ok(BuildRules.can_place(P, [], BuildDefs.WALL, D, 0, x, z) != "", "a wall in a floor slot")
	_ok(BuildRules.can_place(P, [], BuildDefs.WALL, EX, 3, x, z) != "", "a wall on a fourth storey")
	_ok(BuildRules.can_place(P, [], 30, D, 0, x, z) != "", "an unknown piece type is accepted")
	_put(BuildDefs.FLOOR, D, 0, x, z)
	_put(BuildDefs.FLOOR, D, 0, x, z)
	_ok(P.size() == 1, "two pieces in one slot (or the foundation was refused)")
	# walls on all four edges of the foundation, from either side
	_put(BuildDefs.WALL, EX, 0, x, z)
	_put(BuildDefs.WALL_DOOR, EX, 0, x, z + 1)
	_put(BuildDefs.WALL_WINDOW, EZ, 0, x, z)
	_put(BuildDefs.WALL, EZ, 0, x + 1, z)
	_ok(P.size() == 5, "walls on the four edges of a foundation were refused")
	_ok(BuildRules.can_place(P, [], BuildDefs.WALL, EX, 0, x + 2, z) != "", "a wall stands two cells away from any floor")
	# first storey: a floor needs a wall under a side or a pillar under a corner; one more cell may hang on
	_ok(BuildRules.can_place(P, [], BuildDefs.FLOOR, D, 1, x + 3, z) != "", "a floor hangs in the air next to nothing")
	_put(BuildDefs.FLOOR, D, 1, x, z)
	_ok(_has(D, 1, x, z), "a floor on four walls was refused")
	_put(BuildDefs.FLOOR, D, 1, x + 1, z)
	_ok(_has(D, 1, x + 1, z), "a floor resting on the wall next door was refused")
	_put(BuildDefs.FLOOR, D, 1, x + 2, z)
	_ok(_has(D, 1, x + 2, z), "one cell of overhang next to a held floor was refused")
	_ok(BuildRules.can_place(P, [], BuildDefs.FLOOR, D, 1, x + 3, z) != "", "a floor hangs out two cells past its support")
	# walls on the upper floor and on the wall below; a roof on top
	_put(BuildDefs.WALL, EX, 1, x, z)
	_put(BuildDefs.HALF_WALL, EZ, 1, x + 3, z)
	_ok(_has(EX, 1, x, z) and _has(EZ, 1, x + 3, z), "a wall or railing on the upper floor was refused")
	_put(BuildDefs.ROOF, D, 2, x, z)
	_ok(_has(D, 2, x, z), "a roof on an upper wall was refused")
	_put(BuildDefs.WALL, EZ, 2, x, z)
	_ok(not _has(EZ, 2, x, z), "a wall stands on a sloped roof")
	# pillars: on the ground anywhere on the land, they hold a floor
	_put(BuildDefs.PILLAR, BuildDefs.CORNER, 0, x + 3, z + 3)
	_ok(_has(BuildDefs.CORNER, 0, x + 3, z + 3), "a pillar on the ground was refused")
	_put(BuildDefs.FLOOR, D, 1, x + 3, z + 3)
	_ok(_has(D, 1, x + 3, z + 3), "a floor on a pillar was refused")
	_put(BuildDefs.PILLAR, BuildDefs.CORNER, 1, x + 4, z + 4)
	_ok(_has(BuildDefs.CORNER, 1, x + 4, z + 4), "a pillar on a held floor was refused")
	_put(BuildDefs.PILLAR, BuildDefs.CORNER, 1, x + 1, z + 4)
	_ok(not _has(BuildDefs.CORNER, 1, x + 1, z + 4), "a pillar floats on the first storey")
	# stairs: on a floor, and the cell above stays open
	_put(BuildDefs.FLOOR, D, 0, x, z + 1)
	_put(BuildDefs.STAIRS, BuildDefs.ROOM, 0, x, z + 1)
	_ok(_has(BuildDefs.ROOM, 0, x, z + 1), "stairs on a foundation were refused")
	_ok(BuildRules.can_place(P, [], BuildDefs.FLOOR, D, 1, x, z + 1).begins_with("Stairs"), "a floor may close the stairwell")
	_put(BuildDefs.STAIRS, BuildDefs.ROOM, 0, x, z)
	_ok(not _has(BuildDefs.ROOM, 0, x, z), "stairs were built under a floor")
	# taking down: nothing may lose its support
	var n0 := P.size()
	BuildExt.handle(77, "build_take", [BuildRules.key(D, 0, x, z)])                      # walls stand on it
	BuildExt.handle(77, "build_take", [BuildRules.key(D, 1, x + 1, z)])                  # the overhang hangs on it
	BuildExt.handle(77, "build_take", [BuildRules.key(D, 0, x, z + 1)])                  # stairs stand on it
	BuildExt.handle(77, "build_take", [BuildRules.key(BuildDefs.CORNER, 0, x + 3, z + 3)])   # it carries a floor
	_ok(P.size() == n0, "a piece that holds others up could be taken down")
	_ok(BuildRules.can_remove(P, BuildRules.key(D, 0, x, z)) != "" and BuildRules.can_remove(P, 123456) != "", "can_remove gives no reason")
	BuildExt.handle(77, "build_take", [BuildRules.key(D, 2, x, z)])
	BuildExt.handle(77, "build_take", [BuildRules.key(EX, 1, x, z)])
	_ok(P.size() == n0 - 2, "a roof and the wall under it could not be taken down from the top")
	var memo := {}
	for k: int in P:
		_ok(BuildRules.supported(P, k, memo), "a piece is left without support after the checks")
	# a broken save: floating things and whatever stands on them are left out
	var q := {}
	q[BuildRules.key(D, 0, x, z)] = BuildRules.val(BuildDefs.FLOOR, 0, 1, 0)
	q[BuildRules.key(D, 2, x, z)] = BuildRules.val(BuildDefs.FLOOR, 0, 1, 0)
	q[BuildRules.key(EX, 2, x, z)] = BuildRules.val(BuildDefs.WALL, 0, 1, 0)
	q[BuildRules.key(D, 3, x, z)] = BuildRules.val(BuildDefs.ROOF, 0, 0, 0)
	q[BuildRules.key(BuildDefs.ROOM, 1, x, z)] = BuildRules.val(BuildDefs.STAIRS, 0, 1, 0)
	var gone := BuildRules.drop_floating(q)
	_ok(gone.size() == 4 and q.size() == 1, "floating pieces from a broken save were kept (%d left)" % q.size())


static func _cost(o: Vector2i) -> void:
	BuildExt.apply_state({})
	var D := BuildDefs.DECK
	for look in 3:
		for t: int in BuildDefs.PIECES:
			var c := BuildDefs.cost(t, look)
			_ok(int(c.money) > 0 and int(c.wood) + int(c.stone) > 0 and int(c.wood) >= 0 and int(c.stone) >= 0, "piece %d costs nothing" % t)
			var r := BuildDefs.refund(t, look)
			_ok(int(r.wood) == int(c.wood) and int(r.stone) == int(c.stone) and int(r.money) <= int(c.money), "taking piece %d down gives back more than it cost, or not all its material" % t)
	Game.wallet = 100000
	Game.inventory["wood"] = 10
	Game.inventory["stone"] = 3
	var c0 := BuildDefs.cost(BuildDefs.FLOOR, BuildDefs.LOOK_PLANK)
	_put(BuildDefs.FLOOR, D, 0, o.x, o.y, BuildDefs.LOOK_PLANK)
	_ok(Game.wallet == 100000 - int(c0.money) and int(Game.inventory["wood"]) == 10 - int(c0.wood) and int(Game.inventory["stone"]) == 3, "a plank floor did not cost exactly its price")
	var cs := BuildDefs.cost(BuildDefs.WALL, BuildDefs.LOOK_STONE)
	_put(BuildDefs.WALL, BuildDefs.EDGE_X, 0, o.x, o.y, BuildDefs.LOOK_STONE)
	_ok(int(Game.inventory["stone"]) == 3 - int(cs.stone), "a stone wall did not take stone")
	var w1 := Game.wallet
	_put(BuildDefs.WALL, BuildDefs.EDGE_Z, 0, o.x, o.y, BuildDefs.LOOK_STONE)
	_ok(BuildExt.pieces.size() == 2 and Game.wallet == w1 and int(Game.inventory["stone"]) == 0, "a wall was built without enough stone (or was charged for)")
	Game.wallet = 10
	_put(BuildDefs.FLOOR, D, 0, o.x + 1, o.y, BuildDefs.LOOK_PLANK)
	_ok(BuildExt.pieces.size() == 2 and Game.wallet == 10, "a floor was built without enough money")
	# taking down: all the material back, half the money
	Game.wallet = 0
	var wood0 := int(Game.inventory["wood"])
	BuildExt.handle(77, "build_take", [BuildRules.key(BuildDefs.EDGE_X, 0, o.x, o.y)])
	BuildExt.handle(77, "build_take", [BuildRules.key(D, 0, o.x, o.y)])
	_ok(BuildExt.pieces.is_empty() and int(Game.inventory["stone"]) == 3 and int(Game.inventory["wood"]) == wood0 + int(c0.wood), "taking down did not give all the material back")
	_ok(Game.wallet == int(cs.money) / 2 + int(c0.money) / 2, "taking down did not give half the money back")
	BuildExt.handle(77, "build_take", [BuildRules.key(D, 0, o.x, o.y)])
	_ok(Game.wallet == int(cs.money) / 2 + int(c0.money) / 2, "a piece could be taken down twice")
	Game.wallet = 10000000
	Game.inventory["wood"] = 5000
	Game.inventory["stone"] = 5000
	# the limit on pieces
	var full := {}
	for i in BuildDefs.MAX_PIECES:
		full[BuildRules.key(BuildDefs.CORNER, 0, i % 40, 500 + i / 40)] = BuildRules.val(BuildDefs.PILLAR, 0, 0, 0)
	_ok(BuildRules.can_place(full, [], BuildDefs.FLOOR, D, 0, o.x, o.y).begins_with("The ranch is full"), "the piece limit is not enforced")
	BuildExt.pieces = full
	_put(BuildDefs.FLOOR, D, 0, o.x, o.y)
	BuildExt.handle(77, "build_fence", [o.x, o.y, o.x + 2, o.y])
	_ok(BuildExt.pieces.size() == BuildDefs.MAX_PIECES, "the host built past the piece limit")
	BuildExt.apply_state({})


static func _requests(o: Vector2i) -> void:
	BuildExt.apply_state({})
	var w := Game.wallet
	for bad: Array in [[], ["floor"], [1.0, 0, 0, o.x, o.y, 0, 1, 0], [1, 0, 0, o.x, o.y, 0, 1], [1, 0, 0, o.x, o.y, 0, 1, 99], [1, 0, 0, o.x, o.y, 9, 1, 0],
			[1, 7, 0, o.x, o.y, 0, 1, 0], [1, 0, 0, 5000, o.y, 0, 1, 0], [1, 0, -1, o.x, o.y, 0, 1, 0], [99, 0, 0, o.x, o.y, 0, 1, 0], [null], [true, false],
			[1, 0, 0, o.x, o.y, 0, 5, 0], [Vector3.ZERO]]:
		for verb: String in ["build_put", "build_take", "build_fence", "build_door", "build_paint", "build_site", "build_bring", "build_hit", "build_unsite", "build_well"]:
			BuildExt.handle(77, verb, bad)
	_ok(BuildExt.pieces.is_empty() and BuildExt.sites.is_empty() and BuildExt.open.is_empty() and Game.wallet == w, "a bad request changed something")
	_ok(BuildExt.handle(77, "build_nonsense", [1]), "an unknown build_ word is not swallowed")
	# paint: any pot, nothing else changes
	_put(BuildDefs.FLOOR, BuildDefs.DECK, 0, o.x, o.y)
	var k := BuildRules.key(BuildDefs.DECK, 0, o.x, o.y)
	BuildExt.handle(77, "build_paint", [k, 3])
	_ok(BuildRules.v_paint(int(BuildExt.pieces[k])) == 3 and BuildRules.v_type(int(BuildExt.pieces[k])) == BuildDefs.FLOOR, "painting a piece failed")
	BuildExt.handle(77, "build_paint", [k, 44])
	_ok(BuildRules.v_paint(int(BuildExt.pieces[k])) == 3, "an unknown paint was accepted")
	# a look for a piece that has none is ignored, not saved
	_put(BuildDefs.FENCE, BuildDefs.EDGE_X, 0, o.x + 2, o.y, 2)
	_ok(BuildRules.v_look(int(BuildExt.pieces.get(BuildRules.key(BuildDefs.EDGE_X, 0, o.x + 2, o.y), 0))) == 0, "a fence kept a look it does not have")


static func _fences(o: Vector2i) -> void:
	BuildExt.apply_state({})
	var path := BuildRules.fence_path(o.x, o.y, o.x + 3, o.y + 2)
	_ok(path.size() == 5 and path[0] == [BuildDefs.EDGE_X, o.x, o.y] and path[4] == [BuildDefs.EDGE_Z, o.x + 3, o.y + 1], "fence line from corner to corner is wrong")
	_ok(BuildRules.fence_path(o.x + 3, o.y + 2, o.x, o.y).size() == 5 and BuildRules.fence_path(o.x, o.y, o.x, o.y).is_empty(), "fence line backwards / of no length is wrong")
	var wood := int(Game.inventory["wood"])
	BuildExt.handle(77, "build_fence", [o.x, o.y, o.x + 3, o.y + 2])
	_ok(BuildExt.pieces.size() == 5 and int(Game.inventory["wood"]) == wood - 5 * int(BuildDefs.cost(BuildDefs.FENCE, 0).wood), "a drawn fence line did not build 5 pieces for 5 pieces' wood")
	# drawing over it again builds only what is missing
	BuildExt.handle(77, "build_fence", [o.x, o.y, o.x + 4, o.y])
	_ok(BuildExt.pieces.size() == 6, "a second line over the first did not just add the missing piece")
	BuildExt.handle(77, "build_fence", [o.x, o.y, o.x + 60, o.y])
	_ok(BuildExt.pieces.size() == 6, "a fence line longer than the limit was built")
	Game.inventory["wood"] = 2
	BuildExt.handle(77, "build_fence", [o.x, o.y + 4, o.x + 4, o.y + 4])
	_ok(BuildExt.pieces.size() == 8 and int(Game.inventory["wood"]) == 0, "a fence line did not stop when the wood ran out")
	Game.inventory["wood"] = 5000
	# a gate opens and shuts for everybody, and forgets it was open when it is taken down
	var gk := BuildRules.key(BuildDefs.EDGE_X, 0, o.x, o.y + 2)
	_put(BuildDefs.GATE, BuildDefs.EDGE_X, 0, o.x, o.y + 2)
	var was78: Vector3 = BuildExt._test_pos[78]
	for peer: int in [78, 79]:
		BuildExt._test_pos[peer] = BuildRules.slot_pos(gk) + Vector3(0.4, 0.0, 1.0)      # at the gate
	BuildExt.handle(78, "build_door", [gk])
	_ok(BuildExt.open.has(gk), "the gate did not open")
	BuildExt.handle(79, "build_door", [gk])
	_ok(not BuildExt.open.has(gk), "the gate did not shut")
	BuildExt.handle(78, "build_door", [gk])
	BuildExt.handle(78, "build_door", [BuildRules.key(BuildDefs.EDGE_X, 0, o.x, o.y)])
	_ok(BuildExt.open.size() == 1, "a plain fence piece opened like a gate")
	BuildExt.handle(78, "build_take", [gk])
	_ok(BuildExt.open.is_empty(), "a gate that is gone is still open")
	for peer: int in [78, 79]:
		BuildExt._test_pos[peer] = was78


static func _sites(o: Vector2i) -> void:
	BuildExt.apply_state({})
	Game.wallet = 10000000
	var c := BuildDefs.CELL
	var gx := int(round((float(o.x) + 2.5) * c / 1.5))
	var gz := int(round((float(o.y) + 2.5) * c / 1.5))
	var shed: Dictionary = BuildDefs.STRUCTS["shed"]
	_ok(BuildRules.can_place_site(BuildExt.pieces, [], "shed", gx, gz, 0) == "", "a shed is refused on free ranch land")
	# a piece in the way, then the site in the way of a piece
	_put(BuildDefs.FLOOR, BuildDefs.DECK, 0, o.x + 2, o.y + 2)
	_ok(BuildRules.can_place_site(BuildExt.pieces, [], "shed", gx, gz, 0) != "", "a shed may be marked out on top of a floor")
	BuildExt.handle(77, "build_take", [BuildRules.key(BuildDefs.DECK, 0, o.x + 2, o.y + 2)])
	var w0 := Game.wallet
	BuildExt.handle(77, "build_site", [BuildDefs.struct_index("shed"), gx, gz, 1])
	_ok(BuildExt.sites.size() == 1 and Game.wallet == w0 - int(shed.plan), "marking out a shed did not cost its plan")
	if BuildExt.sites.is_empty():
		return
	var s: Dictionary = BuildExt.sites[0]
	var id := int(s.id)
	_ok(BuildExt.site_stage(s) == 0, "a fresh site is not at stage 0")
	_ok(BuildRules.can_place(BuildExt.pieces, BuildExt.sites, BuildDefs.FLOOR, BuildDefs.DECK, 0, o.x + 2, o.y + 2) != "", "a floor may be laid inside a building site")
	BuildExt.handle(77, "build_site", [BuildDefs.struct_index("well"), gx, gz, 0])
	_ok(BuildExt.sites.size() == 1, "two buildings on the same spot")
	# no material on site: hammering does nothing
	BuildExt.handle(77, "build_hit", [id])
	_ok(int(s.w) == 0, "hammering without material moved the work on")
	# half the material: the work stops half way
	Game.inventory["wood"] = int(shed.wood) / 2
	Game.inventory["stone"] = 0
	BuildExt.handle(77, "build_bring", [id])
	_ok(int(s.wood) == int(shed.wood) / 2 and int(Game.inventory["wood"]) == 0, "bringing wood did not move it from the storage to the site")
	for i in 200:
		BuildExt.handle(77, "build_hit", [id])
	_ok(int(s.w) == BuildExt.work_allowed(s) and int(s.w) < int(shed.work) and int(s.w) > 0 and BuildExt.site_stage(s) == 1, "the frame did not stop where the material ran out")
	Game.inventory["wood"] = 500
	Game.inventory["stone"] = 500
	BuildExt.handle(78, "build_bring", [id])
	_ok(int(s.wood) == int(shed.wood) and int(s.stone) == int(shed.stone) and int(Game.inventory["stone"]) == 500 - int(shed.stone), "the site took more or less material than it needs")
	BuildExt.handle(78, "build_bring", [id])
	_ok(int(Game.inventory["wood"]) == 500 - (int(shed.wood) - int(shed.wood) / 2), "a full site took more wood")
	_ok(BuildExt.hammer_power() == 1 and BuildExt.count_done("shed") == 0, "the shed counts before it is finished")
	var hits := 0
	while not BuildExt.site_done(s) and hits < 500:
		BuildExt.handle(77 + hits % 3, "build_hit", [id])
		hits += 1
	_ok(BuildExt.site_done(s) and BuildExt.site_stage(s) == 2 and int(s.w) == int(shed.work), "the shed was not finished by hammering")
	_ok(BuildExt.count_done("shed") == 1 and BuildExt.hammer_power() == 2, "a finished workshop shed does not double the hammer")
	BuildExt.handle(77, "build_hit", [id])
	_ok(int(s.w) == int(shed.work), "a finished building was hammered further")
	# what the other buildings do (they stand far apart: reach is checked on its own in _reach)
	BuildExt.free_reach = true
	_ok(BuildExt.crop_speed() == 1.0 and BuildExt.pen_bonus("cow") == 0 and BuildExt.pen_bonus("chicken") == 0 and BuildExt.shop_price("stand", 0.6) == 0.6, "bonuses are given without the buildings")
	for tid: String in ["greenhouse", "stable", "coop", "stall", "garage", "well", "cabin"]:
		var d: Dictionary = BuildDefs.STRUCTS[tid]
		BuildExt.sites.append({"id": BuildExt.next_site, "t": tid, "gx": gx + 20 * BuildExt.next_site, "gz": gz, "r": 0, "w": int(d.work) - 1, "wood": int(d.wood), "stone": int(d.stone)})
		BuildExt.next_site += 1
	_ok(BuildExt.crop_speed() == 1.0 and BuildExt.pen_bonus("cow") == 0, "an unfinished building already gives its bonus")
	for s2: Dictionary in BuildExt.sites:
		BuildExt.handle(77, "build_hit", [int(s2.id)])
	_ok(BuildExt.crop_speed() == BuildDefs.CROP_SPEED_WITH_GREENHOUSE, "the greenhouse does not speed crops up")
	_ok(BuildExt.pen_bonus("cow") == BuildDefs.PEN_BONUS and BuildExt.pen_bonus("chicken") == BuildDefs.PEN_BONUS and BuildExt.pen_bonus("pig") == 0, "stable / chicken house do not add room")
	_ok(BuildExt.shop_price("stand", 0.6) == BuildDefs.STAND_PRICE_WITH_STALL and BuildExt.shop_price("market", 1.0) == 1.0 and BuildExt.shop_price("diner", 0.5) == 0.5, "the market stall changes the wrong prices")
	var garage := {}
	for s3: Dictionary in BuildExt.sites:
		if String(s3.t) == "garage":
			garage = s3
	var gpos := Vector3(BuildRules.site_x(garage), 0.0, BuildRules.site_z(garage))
	var under := BuildExt.cars_under_roof({"V1": gpos + Vector3(1, 0, 1), "V2": gpos + Vector3(40, 0, 0)})
	_ok(under == ["V1"], "the carport does not find exactly the car that stands under it")
	# the well: waters the planted plots, a few times a day
	var well_id := 0
	for s4: Dictionary in BuildExt.sites:
		if String(s4.t) == "well":
			well_id = int(s4.id)
	while Game.plots.size() < 3:
		Game.plots.append({"t": false, "c": "", "s": 0, "g": 0.0, "w": false})
	Game.plots[0] = {"t": true, "c": "carrot", "s": 0, "g": 0.0, "w": false}
	Game.plots[1] = {"t": true, "c": "", "s": 0, "g": 0.0, "w": false}
	Game.plots[2] = {"t": true, "c": "potato", "s": 3, "g": 0.0, "w": false}
	BuildExt.handle(77, "build_well", [id])
	_ok(not bool(Game.plots[0].w), "the workshop shed gives water")
	BuildExt.handle(77, "build_well", [well_id])
	_ok(bool(Game.plots[0].w) and not bool(Game.plots[1].w) and not bool(Game.plots[2].w), "the well did not water exactly the thirsty crops")
	_ok(BuildExt.well_left() == BuildDefs.WELL_USES_PER_DAY - 1, "the well does not count its buckets")
	for i in 5:
		Game.plots[0].w = false
		BuildExt.handle(77, "build_well", [well_id])
	_ok(not bool(Game.plots[0].w) and BuildExt.well_left() == 0, "the well gives more buckets a day than it should")
	# taking a building down: all its material back, half the plan
	Game.wallet = 0
	Game.inventory["wood"] = 0
	Game.inventory["stone"] = 0
	BuildExt.handle(77, "build_unsite", [id])
	_ok(BuildExt.count_done("shed") == 0 and Game.wallet == int(shed.plan) / 2 and int(Game.inventory["wood"]) == int(shed.wood) and int(Game.inventory["stone"]) == int(shed.stone), "taking the shed down did not give its material and half the plan back")
	BuildExt.handle(77, "build_unsite", [id])
	_ok(Game.wallet == int(shed.plan) / 2, "a building could be taken down twice")
	# the limit on buildings
	var many: Array = []
	for i in BuildDefs.MAX_SITES:
		many.append({"id": i + 1, "t": "well", "gx": 3000 + i * 10, "gz": 0, "r": 0, "w": 0, "wood": 0, "stone": 0})
	_ok(BuildRules.can_place_site({}, many, "shed", gx, gz, 0).begins_with("The ranch has room"), "the limit on buildings is not enforced")
	Game.wallet = 10000000
	Game.inventory["wood"] = 5000
	Game.inventory["stone"] = 5000
	BuildExt.free_reach = false


## Nothing is built into things: trees, stumps, rocks, log piles, decorations (cars, players and props with
## colliders are asked from the physics world and are checked in the picture tour).
static func _things(o: Vector2i) -> void:
	BuildExt.apply_state({})
	var c := BuildDefs.CELL
	var P := BuildExt.pieces
	# a fir of the ranch itself
	var found := false
	for cell: Vector2i in BuildRules._fixed_trees():
		for t: Array in BuildRules._fixed_trees()[cell]:
			var tp: Vector2 = t[0]
			var tc := BuildRules.cell_of(tp.x, tp.y)
			if found or BuildRules.land_reason(BuildDefs.DECK, 0, tc.x, tc.y) != "":
				continue
			found = true
			_ok(BuildRules.can_place(P, [], BuildDefs.FLOOR, BuildDefs.DECK, 0, tc.x, tc.y) == "A tree is in the way.", "a foundation may be laid round a standing fir")
			_ok(BuildRules.can_place(P, [], BuildDefs.FENCE, BuildDefs.EDGE_X, 0, tc.x, tc.y) == "A tree is in the way." or BuildRules.rect_dist(BuildRules.piece_rect(BuildRules.key(BuildDefs.EDGE_X, 0, tc.x, tc.y)), tp) >= BuildRules.TREE_CLEAR, "a fence may run through a fir")
			_ok(BuildRules.can_place_site(P, [], "well", int(round(tp.x / 1.5)), int(round(tp.y / 1.5)), 0) != "" and BuildRules.obstacle_reason(Rect2(tp - Vector2(1.5, 1.5), Vector2(3, 3)), 0) == "A tree is in the way.", "a building may be marked out on a fir")
			_put(BuildDefs.FLOOR, BuildDefs.DECK, 0, tc.x, tc.y)
			BuildExt.handle(77, "build_site", [BuildDefs.struct_index("well"), int(round(tp.x / 1.5)), int(round(tp.y / 1.5)), 0])
			_ok(P.is_empty() and BuildExt.sites.is_empty(), "the host built into a fir")
	_ok(found, "no fir of the ranch stands on free land to test with")
	# the wild land next door (parcel 1, not cleared): tree, stump, logs and rock, each by its own name
	var its := LandPlan.items(1)
	var keep := String(LandExt.phases[1])
	var tree_i := -1
	var rock_i := -1
	for k in its.size():
		if String(its[k].kind) == "tree" and tree_i < 0:
			tree_i = k
		if String(its[k].kind) == "rock" and rock_i < 0:
			rock_i = k
	if tree_i >= 0:
		var it: Dictionary = its[tree_i]
		var at := Rect2((it.pos as Vector2) - Vector2(0.2, 0.2), Vector2(0.4, 0.4))
		var all_gone := LandExt.GONE.repeat(its.size())
		for want: Array in [[LandExt.STANDING, "A tree is in the way."], [LandExt.NO_LOGS, "A tree stump is in the way."], [LandExt.GONE, ""]]:
			LandExt.phases[1] = all_gone.substr(0, tree_i) + String(want[0]) + all_gone.substr(tree_i + 1)
			_ok(BuildRules.obstacle_reason(at, 0) == String(want[1]), "a %s of the wild land is not seen as '%s' (%s)" % [String(want[0]), String(want[1]), BuildRules.obstacle_reason(at, 0)])
		LandExt.phases[1] = all_gone.substr(0, tree_i) + LandExt.NO_STUMP + all_gone.substr(tree_i + 1)
		var pile := LandExt.logs_spot(int(it.uid))
		_ok(BuildRules.obstacle_reason(Rect2(pile - Vector2(0.2, 0.2), Vector2(0.4, 0.4)), 0) == "A pile of logs is in the way.", "a pile of logs is not in the way")
		_ok(BuildRules.obstacle_reason(Rect2(pile - Vector2(0.2, 0.2), Vector2(0.4, 0.4)), 1) == "", "a pile of logs is in the way of an upper floor")
		LandExt.phases[1] = all_gone.substr(0, tree_i) + LandExt.STANDING + all_gone.substr(tree_i + 1)
		_ok(BuildRules.obstacle_reason(at, 2) == "A tree is in the way.", "a standing tree is not in the way of an upper storey")
	if rock_i >= 0:
		var rk: Dictionary = its[rock_i]
		var gone2 := LandExt.GONE.repeat(its.size())
		LandExt.phases[1] = gone2.substr(0, rock_i) + LandExt.STANDING + gone2.substr(rock_i + 1)
		_ok(BuildRules.obstacle_reason(Rect2((rk.pos as Vector2) - Vector2(0.2, 0.2), Vector2(0.4, 0.4)), 0) == "A rock is in the way.", "a rock is not in the way")
	LandExt.phases[1] = keep
	LandExt._claimed_cache = []
	# an old decoration, both ways round
	var mid := Vector2((float(o.x) + 0.5) * c, (float(o.y) + 0.5) * c)
	Game.buildings = [{"id": 990001, "type": "snowman", "x": mid.x, "z": mid.y, "r": 0.0}]
	_ok(BuildRules.can_place(P, [], BuildDefs.FLOOR, BuildDefs.DECK, 0, o.x, o.y) == "A decoration is in the way.", "a foundation may be laid over a snowman")
	_ok(BuildRules.can_place(P, [], BuildDefs.FLOOR, BuildDefs.DECK, 1, o.x, o.y) != "A decoration is in the way.", "a snowman is in the way of an upper floor")
	_put(BuildDefs.FLOOR, BuildDefs.DECK, 0, o.x, o.y)
	_ok(P.is_empty(), "the host built over a snowman")
	Game.buildings = []
	_put(BuildDefs.FLOOR, BuildDefs.DECK, 0, o.x, o.y)
	_put(BuildDefs.WALL, BuildDefs.EDGE_X, 0, o.x, o.y)
	_put(BuildDefs.PILLAR, BuildDefs.CORNER, 0, o.x + 3, o.y + 3)
	_ok(BuildExt.decor_reason(mid.x, mid.y) != "" and BuildExt.decor_reason(mid.x, mid.y - c * 0.5 + 0.2) != "" and BuildExt.decor_reason(float(o.x + 3) * c + 0.2, float(o.y + 3) * c) != "", "a decoration may be put into a built floor, wall or pillar")
	_ok(BuildExt.decor_reason(mid.x + c * 2.0, mid.y + c * 2.0) == "", "a decoration is refused on free land")
	var n0 := Game.buildings.size()
	var w0 := Game.wallet
	Game._handle(77, "build", ["snowman", mid.x, mid.y, 0.0])
	_ok(Game.buildings.size() == n0 and Game.wallet == w0, "the host put a snowman into a built floor")
	Game.buildings = []
	BuildExt.apply_state({})


## The host checks reach: you work where you stand, like every other request in the game.
static func _reach(o: Vector2i, here: Vector3) -> void:
	BuildExt.apply_state({})
	BuildExt.free_reach = false
	var far := here + Vector3(BuildExt.REACH_SITE + BuildExt.LAG + 25.0, 0, 0)
	var D := BuildDefs.DECK
	var k0 := BuildRules.key(D, 0, o.x, o.y)
	var dk := BuildRules.key(BuildDefs.EDGE_X, 0, o.x, o.y)
	# a player the host cannot see at all builds nothing
	BuildExt.handle(4242, "build_put", [BuildDefs.FLOOR, D, 0, o.x, o.y, 0, 1, 0])
	BuildExt._test_pos[77] = far
	_put(BuildDefs.FLOOR, D, 0, o.x, o.y)
	BuildExt.handle(77, "build_fence", [o.x, o.y + 3, o.x + 2, o.y + 3])
	BuildExt.handle(77, "build_site", [BuildDefs.struct_index("well"), int(round((float(o.x) + 3.5) * 2.0)), int(round((float(o.y) + 2.5) * 2.0)), 0])
	_ok(BuildExt.pieces.is_empty() and BuildExt.sites.is_empty(), "a piece, fence or building site was placed from far away")
	BuildExt._test_pos[77] = here
	_put(BuildDefs.FLOOR, D, 0, o.x, o.y)
	_put(BuildDefs.WALL_DOOR, BuildDefs.EDGE_X, 0, o.x, o.y)
	BuildExt.handle(77, "build_site", [BuildDefs.struct_index("well"), int(round((float(o.x) + 3.5) * 2.0)), int(round((float(o.y) + 2.5) * 2.0)), 0])
	_ok(BuildExt.pieces.size() == 2 and BuildExt.sites.size() == 1, "building from close by was refused")
	if BuildExt.pieces.size() != 2 or BuildExt.sites.size() != 1:
		return
	var id := int(BuildExt.sites[0].id)
	var s: Dictionary = BuildExt.sites[0]
	# from far away: no painting, no taking down, no door, no material, no hammering, no tearing down
	BuildExt._test_pos[77] = far
	BuildExt.handle(77, "build_paint", [k0, 3])
	BuildExt.handle(77, "build_take", [dk])
	BuildExt.handle(77, "build_door", [dk])
	BuildExt.handle(77, "build_bring", [id])
	BuildExt.handle(77, "build_hit", [id])
	BuildExt.handle(77, "build_unsite", [id])
	_ok(BuildRules.v_paint(int(BuildExt.pieces[k0])) == 0 and BuildExt.pieces.has(dk) and BuildExt.open.is_empty(), "a piece was painted, taken down or its door opened from far away")
	_ok(int(s.wood) + int(s.stone) == 0 and int(s.w) == 0 and BuildExt.sites.size() == 1, "a building was supplied, hammered or taken down from far away")
	# a door needs you right at it: across the room is too far, at the door is fine
	BuildExt._test_pos[77] = BuildRules.slot_pos(dk) + Vector3(0, 0, 9.0)
	BuildExt.handle(77, "build_door", [dk])
	_ok(BuildExt.open.is_empty(), "a door opened from nine metres away")
	BuildExt._test_pos[77] = BuildRules.slot_pos(dk) + Vector3(0.5, 0, 1.2)
	BuildExt.handle(77, "build_door", [dk])
	_ok(BuildExt.open.has(dk), "a door did not open for the player standing at it")
	# at the site: material and hammer work
	BuildExt._test_pos[77] = BuildExt._site_pos(s) + Vector3(1.0, 0, -2.0)
	BuildExt.handle(77, "build_bring", [id])
	BuildExt.handle(77, "build_hit", [id])
	_ok(int(s.wood) > 0 and int(s.w) > 0, "material and hammer blows were refused right at the site")
	BuildExt._test_pos[77] = here
	BuildExt.handle(77, "build_paint", [k0, 3])
	_ok(BuildRules.v_paint(int(BuildExt.pieces[k0])) == 3, "painting from close by was refused")
	BuildExt.apply_state({})


## What finished buildings do, through the game's own requests (not only the helper functions).
static func _hooks() -> void:
	BuildExt.apply_state({})
	var done := func(tid: String) -> void:
		var d: Dictionary = BuildDefs.STRUCTS[tid]
		BuildExt.sites.append({"id": BuildExt.next_site, "t": tid, "gx": 2000 + 20 * BuildExt.next_site, "gz": 0, "r": 0, "w": int(d.work), "wood": int(d.wood), "stone": int(d.stone)})
		BuildExt.next_site += 1
	# market stall: the Ranch Stand pays 75 % instead of 60 %
	var carrot := int(Defs.ITEMS["carrot"].sell)
	Game.inventory = {"carrot": 10}
	Game.wallet = 0
	Game._handle(77, "sell_all", ["stand"])
	_ok(Game.wallet == int(round(10.0 * float(carrot) * 0.6)), "the Ranch Stand does not pay its usual 60%% without a stall (%d)" % Game.wallet)
	done.call("stall")
	Game.inventory = {"carrot": 10}
	Game.wallet = 0
	Game._handle(77, "sell_all", ["stand"])
	_ok(Game.wallet == int(round(10.0 * float(carrot) * BuildDefs.STAND_PRICE_WITH_STALL)), "with a market stall the Ranch Stand does not pay 75%% (%d)" % Game.wallet)
	# big chicken house: room for more birds
	# --- farm seat --- bought animals wait at the market now, so room is asked of the house itself
	Game.animals = []
	for i in Game.PEN_CAP:
		Game._add_animal("chicken")
	_ok(FarmHouses.room("chicken") == 0, "a full chicken yard still has room without the big chicken house")
	done.call("coop")
	_ok(FarmHouses.room("chicken") == BuildDefs.PEN_BONUS, "the big chicken house does not make room for more birds")
	Game.animals = []
	for i in Game.PEN_CAP:
		Game._add_animal("cow")
	_ok(FarmHouses.room("cow") == 0, "the cow pasture has room beyond its size without a stable (%d)" % FarmHouses.room("cow"))
	Game.animals = []
	# greenhouse: crops grow a quarter faster (the host's own growing step)
	while Game.plots.size() < 1:
		Game.plots.append({"t": false, "c": "", "s": 0, "g": 0.0, "w": false})
	Game.plots[0] = {"t": true, "c": "carrot", "s": 0, "g": 0.0, "w": true}
	Game._host_tick(1.0)
	var slow := float(Game.plots[0].g)
	done.call("greenhouse")
	Game.plots[0] = {"t": true, "c": "carrot", "s": 0, "g": 0.0, "w": true}
	Game._host_tick(1.0)
	_ok(absf(slow - 1.0) < 0.001 and absf(float(Game.plots[0].g) - BuildDefs.CROP_SPEED_WITH_GREENHOUSE) < 0.001, "the greenhouse does not make crops grow a quarter faster (%.2f -> %.2f)" % [slow, float(Game.plots[0].g)])
	Game.wallet = 10000000
	Game.inventory = {"wood": 5000, "stone": 5000}
	BuildExt.apply_state({})


static func _saves(o: Vector2i) -> void:
	BuildExt.apply_state({})
	BuildExt.free_reach = true
	var D := BuildDefs.DECK
	_put(BuildDefs.FLOOR, D, 0, o.x, o.y, 0)
	_put(BuildDefs.WALL_DOOR, BuildDefs.EDGE_X, 0, o.x, o.y, 2)
	_put(BuildDefs.FLOOR, D, 1, o.x, o.y, 1)
	BuildExt.handle(77, "build_fence", [o.x + 2, o.y + 2, o.x + 4, o.y + 2])
	var dk := BuildRules.key(BuildDefs.EDGE_X, 0, o.x, o.y)
	BuildExt.handle(77, "build_door", [dk])
	BuildExt.handle(77, "build_paint", [dk, 4])
	var c := BuildDefs.CELL
	BuildExt.handle(77, "build_site", [BuildDefs.struct_index("well"), int(round((float(o.x) + 3.5) * c / 1.5)), int(round((float(o.y) + 3.5) * c / 1.5)), 2])
	_ok(BuildExt.pieces.size() == 5 and BuildExt.sites.size() == 1, "the test build for the save check did not stand")
	if BuildExt.sites.size() == 1:
		Game.inventory["stone"] = 5
		BuildExt.handle(77, "build_bring", [int(BuildExt.sites[0].id)])
		Game.inventory["stone"] = 5000
	var before_p := BuildExt.pieces.duplicate()
	var before_s := JSON.stringify(BuildExt._sites_packed())
	# through the save file: JSON text and back
	var txt := JSON.stringify(BuildExt.state())
	var back: Variant = JSON.parse_string(txt)
	_ok(back is Dictionary, "the build state is not valid JSON")
	if back is Dictionary:
		BuildExt.apply_state(back)
		_ok(BuildExt.pieces == before_p, "pieces changed on the way through the save file")
		_ok(JSON.stringify(BuildExt._sites_packed()) == before_s, "building sites changed on the way through the save file")
		_ok(BuildExt.open.has(dk) and BuildExt.open.size() == 1, "the open door was not saved")
		_ok(BuildRules.v_paint(int(BuildExt.pieces.get(dk, 0))) == 4 and BuildRules.v_look(int(BuildExt.pieces.get(dk, 0))) == 2, "paint or look were not saved")
		_ok(BuildExt.next_site == 2, "the next site number was not saved")
	# through the network to a late joiner: the same dictionary as plain data
	var wire: Variant = bytes_to_var(var_to_bytes(BuildExt.state()))
	BuildExt.apply_state(wire)
	_ok(BuildExt.pieces == before_p and JSON.stringify(BuildExt._sites_packed()) == before_s, "the build changed on the way to a late joiner")
	# a save from before building existed: empty, and the version is brought up to date
	BuildExt.apply_state({})
	_ok(BuildExt.pieces.is_empty() and BuildExt.sites.is_empty() and BuildExt.open.is_empty() and BuildExt.next_site == 1, "an old save without a build does not load as an empty ranch")
	_ok(int(BuildExt.migrate({}).get("v", 0)) == BuildExt.STATE_V and int(BuildExt.migrate({"v": 0, "p": [1]}).get("v", 0)) == BuildExt.STATE_V, "an old build state is not brought up to the current version")
	_ok(int(BuildExt.state().get("v", 0)) == BuildExt.STATE_V, "the build state does not carry its version")
	# rubbish in a save: unknown pieces, wrong slots, texts, negative numbers, unknown buildings - all left out
	var good := BuildRules.pack(BuildRules.key(D, 0, o.x, o.y), BuildRules.val(BuildDefs.FLOOR, 0, 1, 0))
	var rubbish := {"v": 1, "p": [good, "x", -5, null, BuildRules.pack(BuildRules.key(D, 0, o.x + 1, o.y), BuildRules.val(29, 0, 0, 0)),
		BuildRules.pack(BuildRules.key(D, 0, o.x + 1, o.y), BuildRules.val(BuildDefs.WALL, 0, 0, 0)), [1, 2], 1.0e30,
		BuildRules.pack(BuildRules.key(BuildDefs.EDGE_X, 1, o.x + 3, o.y), BuildRules.val(BuildDefs.WALL, 0, 0, 0))],
		"o": [BuildRules.key(D, 0, o.x, o.y), "y", 99], "s": [[1, 99, 0, 0, 0, 0, 0, 0], "z", [2, 0, 1], [3, 0, 10, 10, 0, 999999, 999999, -4]], "n": "many"}
	BuildExt.apply_state(rubbish)
	_ok(BuildExt.pieces.size() == 1 and BuildExt.pieces.has(BuildRules.key(D, 0, o.x, o.y)), "rubbish pieces from a save were kept (%d)" % BuildExt.pieces.size())
	_ok(BuildExt.open.is_empty(), "a floor from a save is 'open' like a door")
	_ok(BuildExt.sites.size() == 1 and int(BuildExt.sites[0].w) <= int(BuildDefs.STRUCTS["shed"].work) and int(BuildExt.sites[0].stone) == 0, "rubbish building sites from a save were kept")
	BuildExt.apply_state({"p": "nonsense", "s": 7, "o": {}, "v": "x"})
	_ok(BuildExt.pieces.is_empty() and BuildExt.sites.is_empty(), "a nonsense build state was not reset to empty")
	# the change list a friend's PC applies
	_ok(BuildExt._apply_op(BuildExt.OP_SET, good) and BuildExt.pieces.size() == 1, "a friend's PC does not take a new piece")
	_ok(not BuildExt._apply_op(BuildExt.OP_SET, BuildRules.pack(BuildRules.key(D, 0, o.x, o.y), BuildRules.val(27, 0, 0, 0))), "a friend's PC takes an unknown piece")
	_ok(not BuildExt._apply_op(99, 1) and not BuildExt._apply_op(BuildExt.OP_OPEN, 4242) and not BuildExt._apply_op(BuildExt.OP_WORK, (55 << 20) | 3), "a friend's PC takes rubbish changes")
	_ok(BuildExt._apply_op(BuildExt.OP_DEL, BuildRules.key(D, 0, o.x, o.y)) and BuildExt.pieces.is_empty(), "a friend's PC does not take a piece away")
	# how much travels: 400 pieces to a late joiner
	var big := {}
	for i in 400:
		big[BuildRules.key(BuildDefs.CORNER, 0, o.x + i % 20, o.y + i / 20)] = BuildRules.val(BuildDefs.PILLAR, 0, i % 3, i % 8)
	BuildExt.pieces = big
	var bytes := var_to_bytes(BuildExt.state()).size()
	_ok(bytes < 6000, "400 pieces are %d bytes for a late joiner (should stay under 6000)" % bytes)
	_ok(JSON.stringify(BuildExt.state()).length() < 6500, "400 pieces are too long in the save file")
	BuildExt.apply_state({})
