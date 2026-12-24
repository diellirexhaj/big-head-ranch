class_name CityPlan
extends RefCounted
## New Evergreen (city seat): the PLAN of the downtown as plain data - streets, blocks and one row per building.
## No nodes are made here, so the same plan can be checked by the selftest and built on every PC alike.

const NAME := "New Evergreen"
const ZONE := Rect2(168, 290, 194, 72)
const FLAT := Rect2(170, 290, 190, 72)
const AVE_Z := 326.0        # Garland Avenue (east-west)
const AVE_W := 12.0
const RIVER_Z := 297.0      # Riverside Row (east-west, along the river)
const RIVER_W := 7.0
const CROSS_X: Array[float] = [205.0, 250.0, 340.0]
const CROSS_W := 8.0
const GATE_X := 295.0       # the road in from the Grand Bridge
const GATE_W := 10.0
const SLAB_Y := 0.12        # sidewalk height
const G_H := 4.4            # ground floor height
const F_H := 3.2            # upper floor height
const PLAZA := Rect2(277, 332, 36, 13)
const TREE_POS := Vector2(295, 340)

## Blocks (raised sidewalks): north band between Riverside Row and the avenue, south band behind the avenue.
const N_Z0 := 300.5
const N_Z1 := 320.0
const S_Z0 := 332.0
const S_Z1 := 358.5
const N_BLOCKS: Array[Vector2] = [Vector2(176, 201), Vector2(209, 246), Vector2(254, 290), Vector2(300, 336), Vector2(344, 358)]
const S_BLOCKS: Array[Vector2] = [Vector2(176, 201), Vector2(209, 246), Vector2(254, 336), Vector2(344, 358)]

const WALLS: Array[String] = ["#9a4a3a", "#7d3b33", "#b5654a", "#c9b79a", "#8a8f99", "#a86f4f", "#6f4e45", "#d8cdb8", "#93565a", "#5f6f7a", "#b98d6a", "#7a5a48"]
const TRIMS: Array[String] = ["#efe6d2", "#d9cbb0", "#3a3f48", "#f4f1ea", "#2f4a3a", "#5b3a2a"]
const AWNS: Array[String] = ["#b3262b", "#1f6b46", "#1d4f8f", "#d9a21f", "#6a2b6f", "#c2552a", "#22757a", "#8a1f3a"]

## Shop signs: [name, kind]. kind: cafe / food / shop / club. All names are made up for this game.
const SHOPS: Array = [
	["Blitzen's Diner", "food"], ["Mistletoe Bakery", "food"], ["North Star Books", "shop"], ["Tinsel & Toys", "shop"],
	["The Blue Spruce Jazz Club", "club"], ["The Cocoa Corner", "cafe"], ["Garland Grill", "food"], ["Mama Noel's Trattoria", "food"],
	["Lantern Lane Tea Room", "cafe"], ["Frostbite Pizza", "food"], ["Sugarplum Sweets", "shop"], ["Holly Jolly Deli", "food"],
	["Pinecone Records", "shop"], ["Nutcracker Tailors", "shop"], ["Silver Bell Jewelers", "shop"], ["Yule Log Tavern", "food"],
	["Comet Camera", "shop"], ["Cinnamon Stick Bakery", "food"], ["Gingerbread Hardware", "shop"], ["Peppermint Pharmacy", "shop"],
	["Jingle Barbershop", "shop"], ["Snowglobe Gifts", "shop"], ["Starlight Noodles", "food"], ["Chestnut Street Flowers", "shop"],
	["Polar Post Office", "shop"], ["Kringle's Bagels", "food"], ["Evergreen Grocer", "shop"], ["Sleighbell Shoes", "shop"],
	["Icicle Ice Cream", "food"], ["Reindeer Records & Tapes", "shop"], ["Northwind Laundry", "shop"], ["Frosty's Hot Dogs", "food"],
]


static func flat_rects() -> Array:
	return [FLAT]


static func roads() -> Array:
	var r: Array = []
	r.append([[Vector2(GATE_X, 230), Vector2(GATE_X, 300)], GATE_W, "asphalt"])
	r.append([[Vector2(GATE_X, 300), Vector2(GATE_X, AVE_Z)], GATE_W, "asphalt"])
	r.append([[Vector2(174, AVE_Z), Vector2(360, AVE_Z)], AVE_W, "asphalt"])
	r.append([[Vector2(201, RIVER_Z), Vector2(344, RIVER_Z)], RIVER_W, "asphalt"])
	for x: float in CROSS_X:
		r.append([[Vector2(x, RIVER_Z), Vector2(x, 358)], CROSS_W, "asphalt"])
	return r


static func places() -> Array:
	return [
		[NAME, Vector2(268, 326), "town"],
		["Evergreen Plaza", TREE_POS, "xmas"],
		["Hotel Tannenbaum", Vector2(295, 354), "poi"],
		["Snowcap Coffee", Vector2(274, 340), "shop"],
		["Blue Spruce Jazz Club", Vector2(228, 318), "fun"],
	]


## Every block as Rect2 (x, z, w, d).
static func blocks() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for b: Vector2 in N_BLOCKS:
		out.append(Rect2(b.x, N_Z0, b.y - b.x, N_Z1 - N_Z0))
	for b: Vector2 in S_BLOCKS:
		out.append(Rect2(b.x, S_Z0, b.y - b.x, S_Z1 - S_Z0))
	return out


## One Dictionary per building. Deterministic (fixed seed).
static func buildings() -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261224
	var out: Array[Dictionary] = []
	var block := 0
	# north band: shops on the avenue (front, +z), brownstone stoops on Riverside Row (back)
	for b: Vector2 in N_BLOCKS:
		_row(out, rng, b.x + 2.2, b.y - 2.2, 317.0, 14.0, 1.0, 3, 7, block, "stoop")
		block += 1
	# south band: a low shop row on the avenue and a taller row behind it (the skyline)
	var s_rows: Array[Vector2] = [Vector2(178.2, 198.8), Vector2(211.2, 243.8), Vector2(256.2, 277), Vector2(313, 333.8), Vector2(346.2, 355.8)]
	for sr: Vector2 in s_rows:
		_row(out, rng, sr.x, sr.y, 335.0, 10.0, -1.0, 3, 5, block, "none")
		block += 1
	var back_rows: Array[Vector2] = [Vector2(178.2, 198.8), Vector2(211.2, 243.8), Vector2(256.2, 283), Vector2(307, 333.8), Vector2(346.2, 355.8)]
	for br: Vector2 in back_rows:
		_row(out, rng, br.x, br.y, 345.0, 12.5, -1.0, 6, 9, block, "blank")
		block += 1
	# the hotel closes the plaza
	var hotel := _one(rng, 295.0, 353.75, 24.0, 7.5, -1.0, 9, block)
	hotel["kind"] = "hotel"
	hotel["shop_f"] = "Hotel Tannenbaum"
	hotel["shop_kind"] = "hotel"
	hotel["wall"] = "#c9b79a"
	hotel["trim"] = "#efe6d2"
	hotel["awn"] = "#8a1f3a"
	hotel["style"] = "tower"
	hotel["back"] = "blank"
	out.append(hotel)
	# plaza cafes: the two buildings beside the plaza get a cafe front on their plaza side
	for d: Dictionary in out:
		if d["facing"] < 0.0 and is_equal_approx(d["d"], 10.0):
			if is_equal_approx(d["x1"], 277.0):
				d["side_shop"] = "Snowcap Coffee"
				d["side_dir"] = 1.0     # world +x side
			elif is_equal_approx(d["x0"], 313.0):
				d["side_shop"] = "Candlewick Cafe"
				d["side_dir"] = -1.0
	# shop names: the first N of the list, dealt out in a fixed shuffled order
	var slots: Array[Dictionary] = []
	for d: Dictionary in out:
		if d["shop_f"] == "?":
			slots.append(d)
	var order: Array[int] = []
	for i in slots.size():
		order.append(i % SHOPS.size())
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := order[i]
		order[i] = order[j]
		order[j] = t
	for i in slots.size():
		var s: Array = SHOPS[order[i]]
		slots[i]["shop_f"] = s[0]
		slots[i]["shop_kind"] = s[1]
	return out


static func _row(out: Array[Dictionary], rng: RandomNumberGenerator, x0: float, x1: float, zfront: float, depth: float, facing: float, fmin: int, fmax: int, block: int, back: String) -> void:
	var length := x1 - x0
	var n: int = maxi(1, roundi(length / 9.0))
	var cuts: Array[float] = [x0]
	for i in range(1, n):
		cuts.append(x0 + length * float(i) / float(n) + rng.randf_range(-1.1, 1.1))
	cuts.append(x1)
	var prev: Dictionary = {}
	for i in n:
		var w := cuts[i + 1] - cuts[i]
		var cz := zfront - facing * depth * 0.5
		var d := _one(rng, (cuts[i] + cuts[i + 1]) * 0.5, cz, w, depth, facing, rng.randi_range(fmin, fmax), block)
		d["back"] = back
		d["shop_f"] = "?" if back != "blank" else ""
		d["end_l"] = i == 0
		d["end_r"] = i == n - 1
		var guard := 0
		while not prev.is_empty() and guard < 20 and (d["wall"] == prev["wall"] or d["floors"] == prev["floors"] or d["scheme"] == prev["scheme"] or d["deco"][0] == prev["deco"][0] or d["awn"] == prev["awn"]):
			guard += 1
			if d["wall"] == prev["wall"]:
				d["wall"] = WALLS[rng.randi_range(0, WALLS.size() - 1)]
			if d["floors"] == prev["floors"]:
				d["floors"] = rng.randi_range(fmin, fmax)
			if d["scheme"] == prev["scheme"]:
				d["scheme"] = rng.randi_range(0, 7)
			if d["deco"][0] == prev["deco"][0]:
				d["deco"] = _deco(rng)
			if d["awn"] == prev["awn"]:
				d["awn"] = AWNS[rng.randi_range(0, AWNS.size() - 1)]
		out.append(d)
		prev = d


static func _deco(rng: RandomNumberGenerator) -> Array[int]:
	var a := rng.randi_range(0, 7)
	var b := rng.randi_range(0, 7)
	while b == a:
		b = rng.randi_range(0, 7)
	return [a, b]


static func _one(rng: RandomNumberGenerator, cx: float, cz: float, w: float, depth: float, facing: float, floors: int, block: int) -> Dictionary:
	var styles: Array[String] = ["brick", "brown", "brick", "stone"]
	return {
		"cx": cx, "cz": cz, "w": w, "d": depth, "facing": facing, "floors": floors, "block": block,
		"x0": cx - w * 0.5, "x1": cx + w * 0.5,
		"kind": "row", "style": styles[rng.randi_range(0, 3)] if floors < 8 else "tower",
		"wall": WALLS[rng.randi_range(0, WALLS.size() - 1)], "trim": TRIMS[rng.randi_range(0, TRIMS.size() - 1)],
		"awn": AWNS[rng.randi_range(0, AWNS.size() - 1)],
		"shop_f": "", "shop_kind": "", "back": "none", "side_shop": "", "side_dir": 0.0,
		"end_l": false, "end_r": false,
		"deco": _deco(rng), "scheme": rng.randi_range(0, 7), "litmode": rng.randi_range(0, 4),
		"seed": rng.randi(), "tank": floors >= 5 and rng.randf() < 0.6,
	}


## Rule checks (empty list = all good).
static func selftest() -> Array:
	var fails: Array = []
	var rd := roads()
	var first: Array = rd[0][0]
	if first[0] != Vector2(295, 230) or first[1] != Vector2(295, 300):
		fails.append("the bridge road row (295,230)->(295,300) is missing")
	if rd.size() < 5:
		fails.append("street grid needs an avenue and three cross streets")
	var bs := buildings()
	if bs.size() < 30:
		fails.append("too few buildings: %d" % bs.size())
	var names: Dictionary = {}
	var prev: Dictionary = {}
	for d: Dictionary in bs:
		var r := Rect2(d["x0"], d["cz"] - d["d"] * 0.5, d["w"], d["d"])
		if not ZONE.encloses(r):
			fails.append("building outside the city zone at %.0f,%.0f" % [d["cx"], d["cz"]])
		if d["w"] < 4.0:
			fails.append("building too narrow at %.0f,%.0f" % [d["cx"], d["cz"]])
		for row: Array in rd:
			var a: Vector2 = row[0][0]
			var b: Vector2 = row[0][1]
			var hw: float = float(row[1]) * 0.5
			var road := Rect2(minf(a.x, b.x) - hw, minf(a.y, b.y), absf(b.x - a.x) + hw * 2.0, absf(b.y - a.y)) if is_equal_approx(a.x, b.x) else Rect2(minf(a.x, b.x), minf(a.y, b.y) - hw, absf(b.x - a.x), hw * 2.0)
			if road.intersects(r):
				fails.append("building on a road at %.0f,%.0f" % [d["cx"], d["cz"]])
		if PLAZA.intersects(r) and d["kind"] != "hotel":
			fails.append("building on the plaza at %.0f,%.0f" % [d["cx"], d["cz"]])
		for nm: String in [d["shop_f"], d["side_shop"]]:
			if nm != "":
				if names.has(nm):
					fails.append("shop name used twice: " + nm)
				names[nm] = true
		if not prev.is_empty() and prev["block"] == d["block"]:
			if prev["wall"] == d["wall"] or prev["scheme"] == d["scheme"] or prev["deco"][0] == d["deco"][0] or prev["floors"] == d["floors"]:
				fails.append("neighbours look alike at %.0f,%.0f" % [d["cx"], d["cz"]])
		prev = d
	for must: String in ["Blitzen's Diner", "Mistletoe Bakery", "North Star Books", "Tinsel & Toys", "The Blue Spruce Jazz Club", "Hotel Tannenbaum", "Snowcap Coffee"]:
		if not names.has(must):
			fails.append("missing shop: " + must)
	return fails
