extends RefCounted
## The map screen's and the minimap's one source of places, roads, areas, water and routes (ui1 seat,
## docs/full/ART_UI_PLAN.md 6). The same shapes on today's map and on Evergreen Valley (MapPlan.on()), so the
## screen never asks which map it is on. Built once per world and cached; routes on demand.
## Use it with:  const MapData := preload("res://scripts/ext/playui/map_data.gd")

const CHIPS := ["all", "ranch", "shops", "food", "work", "fun", "wild", "story", "friends", "pins"]
const CHIP_WORD := {"all": "All", "ranch": "Ranch", "shops": "Shops", "food": "Food", "work": "Work", "fun": "Fun",
	"wild": "Wild", "story": "Story", "friends": "Friends", "pins": "My pins"}
const CHIP_GLYPH := {"all": "all", "ranch": "ranch", "shops": "shop", "food": "food", "work": "work", "fun": "fun",
	"wild": "wild", "story": "story", "friends": "friend", "pins": "pin"}
const KIND_WORD := {"ranch": "Ranch", "shops": "Shop", "food": "Food", "work": "Work", "fun": "Fun", "wild": "Wild",
	"story": "Story"}
## Players keep their own colours as identity (dots, name tags, their pins): muted, readable on paper, never gold.
const PLAYER_COLS := [Color("#3d6fa8"), Color("#c4513a"), Color("#2f7a4f"), Color("#7b4fa0"), Color("#c26a1e"),
	Color("#2a8a8a"), Color("#a8456e"), Color("#5d6b2a"), Color("#6b4a2e"), Color("#4a5a7a")]

## One line about what you do there, by place id (new map) or shop id (today).
const WHAT := {
	"general": "Seeds, feed, food and Christmas things.", "diner": "A warm meal when you are hungry.",
	"bank": "Loans and savings.", "bank_hq": "Loans and savings.", "livestock": "Buy and sell animals.",
	"clothes": "New outfits and warm coats.", "outfitters": "Outdoor gear and clothes.",
	"dealer": "Cars, trucks, the tractor and trailers.", "hardware": "Tools and building parts.",
	"market": "Groceries.", "clinic": "Patch yourself up.", "garage": "Repairs for your car.",
	"tuning": "Make your car faster and louder.", "gas": "Fuel for cars and trucks.", "gas2": "Fuel for cars and trucks.",
	"butcher": "Sells meat and buys your animals' meat.", "furniture": "Furniture for your house.",
	"coffee": "Cocoa, coffee and a warm seat.", "toys": "Toys and gifts.", "realty": "Buy land and houses.",
	"post": "Delivery jobs on the order board.", "hotel": "A bed for the night.", "casino": "Cards, slots and luck.",
	"cinema": "Films on the big screen.", "arcade": "Arcade games and prizes.", "gym": "Boxing ring and training.",
	"lumber": "Logs in, planks out: work for a truck.", "toyworks": "Help build toys for Christmas.",
	"xmasmarket": "Stalls and lights by the big tree.", "funfair": "Rides and games.",
	"rink": "Skating and cocoa cabins.", "sledhill": "Slide down the big hill with friends.",
	"raceway": "Race your car on the circuit.", "dragstrip": "Quarter-mile drag races.",
	"campground": "Tents, a fire and the forest.", "northpole": "Visit Santa's lodge.",
	"range": "Practise with your rifle.", "meadows_trailhead": "Hunting ground, no predators.",
	"castle": "An old castle on the hill.", "station": "Trains to the valley.", "terminal": "Flights and the airfield.",
	"hangars": "Planes and hangars.", "treefarm": "Christmas trees to cut and sell.",
	"auction": "Buy and sell horses.", "cavebar": "Music in a cave.", "library": "Books and quiet.",
	"cityhall": "The mayor and the sheriff.", "chapel": "The old chapel.", "school": "Maple Hill School.",
	"radio": "The valley's radio station.",
}
## Shop id -> glyph (today's NavTasks ids and the new map's place ids).
const GLYPH_OF := {
	"gas": "fuel", "gas2": "fuel", "garage": "garage", "tuning": "garage", "dealer": "garage", "trailers": "garage",
	"bank": "bank", "bank_hq": "bank", "cityhall": "bank", "clinic": "clinic", "clothes": "clothes",
	"outfitters": "clothes", "terminal": "airfield", "hangars": "airfield", "castle": "mansion", "realty": "home",
	"hotel": "home", "chapel": "home", "school": "home", "library": "work", "post": "work",
}
const FOOD_IDS := ["diner", "coffee", "butcher", "market"]

static var _built := -1                 # which map the cache is for (-1 none, 0 today, 1 new)
static var _places: Array = []          # {id, name, chip, glyph, pos, area, what, tier, rank}
static var _roads: Array = []           # {pts: PackedVector2Array, rank: 0 highway .. 3 drive}
static var _areas: Array = []           # {name, poly: PackedVector2Array, kind: "town" / "area" / "wild" / "ranch", at}
static var _streets: Array = []         # {name, at: Vector2, dir: Vector2}
static var _water: Array = []           # {poly: PackedVector2Array} or {line: PackedVector2Array, w: float}
static var _features: Array = []        # {line: PackedVector2Array, w} or {poly: PackedVector2Array}
static var _blds: Array = []            # PackedVector2Array, one building box each (near tier)
static var _counts: Dictionary = {}
static var _bounds := Rect2()


static func new_map() -> bool:
	return MapPlan.on()


## Build the cache for the map this run plays on (cheap after the first call).
static func ensure() -> void:
	var want := 1 if new_map() else 0
	if _built == want:
		return
	_built = want
	_places.clear()
	_roads.clear()
	_areas.clear()
	_streets.clear()
	_water.clear()
	_features.clear()
	_blds.clear()
	if want == 1:
		_build_new()
	else:
		_build_today()
	_counts.clear()
	for p: Dictionary in _places:
		_counts[p.chip] = int(_counts.get(p.chip, 0)) + 1


## Forget the cache (a new world was built).
static func reset() -> void:
	_built = -1


static func bounds() -> Rect2:
	ensure()
	return _bounds


static func valley_name() -> String:
	return String(MapPlan.data().get("name", "Evergreen Valley")) if new_map() else "Snowy Valley"


static func places() -> Array:
	ensure()
	return _places


static func roads() -> Array:
	ensure()
	return _roads


static func areas() -> Array:
	ensure()
	return _areas


static func streets() -> Array:
	ensure()
	return _streets


static func water() -> Array:
	ensure()
	return _water


static func features() -> Array:
	ensure()
	return _features


static func buildings() -> Array:
	ensure()
	return _blds


## How many places of a chip exist (not how many are on screen).
static func count(chip: String) -> int:
	ensure()
	if chip == "all":
		return _places.size()
	return int(_counts.get(chip, 0))


## The road route from one spot to another as map points (x, z): starts at `from`, ends at `to`.
static func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	if new_map():
		var r3 := MapPlan.route(Vector3(from.x, 0.0, from.y), Vector3(to.x, 0.0, to.y))
		var out := PackedVector2Array()
		for q: Vector3 in r3:
			var v := Vector2(q.x, q.z)
			if out.is_empty() or out[out.size() - 1].distance_squared_to(v) > 0.04:
				out.append(v)
		if out.size() < 2:
			out = PackedVector2Array([from, to])
		return out
	return NavGraph.route(from, to)


static func length(path: PackedVector2Array) -> float:
	return NavGraph.length(path)


## The area name of a spot ("Old Town", "Bear Woods", the valley).
static func area_at(p: Vector2) -> String:
	ensure()
	if new_map():
		var w := MapPlan.wild_at(p.x, p.y)
		if w != "":
			for a: Dictionary in MapPlan.wild_areas():
				if String(a.id) == w:
					return String(a.name)
		var d := MapPlan.district_at(p.x, p.y)
		if d != "":
			return _district_word(MapPlan.district(d))
		return valley_name()
	if MapBuilder.RANCH.has_point(p):
		return "Big Head Ranch"
	if MapBuilder.TOWN.has_point(p):
		return "Old Town"
	var best := ""
	var bd := 140.0
	for a: Dictionary in _areas:
		if String(a.kind) == "town" and (a.at as Vector2).distance_to(p) < bd:
			bd = (a.at as Vector2).distance_to(p)
			best = String(a.name)
	return best if best != "" else valley_name()


## The colour a player is known by (from their name, so it stays the same on every PC and every day).
static func player_col(peer: int) -> Color:
	return name_col(Net.player_name(peer))


static func name_col(n: String) -> Color:
	var h := 0
	for i in n.length():
		h = (h * 31 + n.unicode_at(i)) % 1000003
	return PLAYER_COLS[h % PLAYER_COLS.size()]


static func dist_text(m: float) -> String:
	if m < 995.0:
		return "%d m" % maxi(10, int(round(m / 10.0)) * 10)
	return "%.1f km" % (m / 1000.0)


## "3 min by car - 17 min walking" (car 40 km/h, walking 5 km/h).
static func time_text(m: float) -> String:
	var car := maxi(1, int(ceil(m / (40000.0 / 60.0))))
	var walk := maxi(1, int(ceil(m / (5000.0 / 60.0))))
	return "%d min by car - %d min walking" % [car, walk]


# ------------------------------------------------------------------------------------------------ the new map
static func _district_word(ds: Dictionary) -> String:
	var n := String(ds.get("name", ""))
	var cut := n.find(" (")
	if cut > 0:
		n = n.substr(0, cut)
	if String(ds.get("kind", "")) == "ranch":
		return "Big Head Ranch"
	return n


static func _poly(src: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q: Array in src:
		out.append(Vector2(float(q[0]), float(q[1])))
	return out


static func _centroid(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for q in poly:
		c += q
	return c / maxf(1.0, float(poly.size()))


static func _build_new() -> void:
	var b: Array = MapPlan.data().get("bounds", [-1500, -1050, 1400, 1000])
	_bounds = Rect2(float(b[0]), float(b[1]), float(b[2]) - float(b[0]), float(b[3]) - float(b[1]))
	for ds: Dictionary in MapPlan.districts():
		var poly := _poly(ds.get("poly", []))
		if poly.size() < 3:
			continue
		var k := String(ds.get("kind", ""))
		if k == "secret":
			continue   # Starfall House stays hidden: no outline, no name on the map
		var kind := "town" if k in ["town", "city"] else ("ranch" if k == "ranch" else "area")
		_areas.append({"name": _district_word(ds), "poly": poly, "kind": kind, "at": _centroid(poly)})
	for wa: Dictionary in MapPlan.wild_areas():
		var poly := _poly(wa.get("poly", []))
		if poly.size() < 3:
			continue
		_areas.append({"name": String(wa.name), "poly": poly, "kind": "wild", "at": _centroid(poly)})
		var signs: Array = wa.get("signs", [])
		var at := _centroid(poly)
		if signs.size() > 0:
			at = Vector2(float(signs[0][0]), float(signs[0][1]))
		var pred := bool(wa.get("predators", false))
		_add("wild_" + String(wa.id), String(wa.name), "wild", "wild", at, String(wa.name),
			"Wild land: hunting%s." % (" - bears and wolves" if pred else ", no predators"), 1)
	var rank := {"highway": 0, "main": 1, "road": 1, "street": 2, "lane": 2, "alley": 3, "drive": 3}
	for e: Dictionary in MapPlan.edges():
		var pts := PackedVector2Array()
		for q: Array in e.get("pts", []):
			pts.append(Vector2(float(q[0]), float(q[1])))
		if pts.size() >= 2:
			_roads.append({"pts": pts, "rank": int(rank.get(String(e.get("cls", "")), 2))})
	for c: Dictionary in MapPlan.circles():
		var ring := PackedVector2Array()
		for i in 17:
			ring.append(Vector2(float(c.x), float(c.z)) + Vector2.from_angle(TAU * i / 16.0) * float(c.get("r", 8.0)))
		_roads.append({"pts": ring, "rank": 2})
	for s: Dictionary in MapPlan.streets():
		var pts := _poly(s.get("pts", []))
		if pts.size() < 2 or String(s.get("cls", "")) in ["highway", "drive", "alley"]:
			continue
		var mid := pts.size() / 2
		var a := pts[maxi(0, mid - 1)]
		var c2 := pts[mini(pts.size() - 1, mid + 1)] if pts.size() > 2 else pts[1]
		_streets.append({"name": String(s.name), "at": (a + c2) * 0.5, "dir": (c2 - a).normalized()})
	var wd: Dictionary = MapPlan.data().get("water", {})
	var lake: Dictionary = wd.get("lake", {})
	if not lake.is_empty():
		var lc := Vector2(float(lake.c[0]), float(lake.c[1]))
		var ring2 := PackedVector2Array()
		for i in 48:
			var t := TAU * i / 48.0
			ring2.append(lc + Vector2(cos(t) * float(lake.rx), sin(t) * float(lake.rz)))
		_water.append({"poly": ring2, "name": String(lake.get("name", ""))})
	for rv: Dictionary in wd.get("rivers", []):
		var line := _poly(rv.get("pts", []))
		if line.size() >= 2:
			_water.append({"line": line, "w": float(rv.get("w", 12.0))})
	for f: Dictionary in MapPlan.features():
		var k := String(f.get("kind", ""))
		if not k in ["runway", "taxiway", "apron", "strip", "track", "square"]:
			continue
		if f.has("rect"):
			var r: Array = f.rect
			var rp := PackedVector2Array([Vector2(float(r[0]), float(r[1])), Vector2(float(r[0]) + float(r[2]), float(r[1])),
				Vector2(float(r[0]) + float(r[2]), float(r[1]) + float(r[3])), Vector2(float(r[0]), float(r[1]) + float(r[3]))])
			_features.append({"poly": rp})
		elif f.has("pts"):
			var fl := _poly(f.pts)
			if bool(f.get("closed", false)) and fl.size() >= 3:
				fl.append(fl[0])
			_features.append({"line": fl, "w": float(f.get("w", 8.0))})
	for l: Dictionary in MapPlan.lots():
		var bd: Dictionary = l.get("bld", {})
		if bd.is_empty() or String(l.get("kind", "")) == "pad":
			continue
		var yaw := deg_to_rad(float(l.get("yaw", 0.0)))
		var c3 := Vector2(float(bd.x), float(bd.z))
		var hx := Vector2(cos(yaw), -sin(yaw)) * float(bd.w) * 0.5
		var hz := Vector2(sin(yaw), cos(yaw)) * float(bd.d) * 0.5
		_blds.append(PackedVector2Array([c3 - hx - hz, c3 + hx - hz, c3 + hx + hz, c3 - hx + hz]))
	for p: Dictionary in MapPlan.places():
		var id := String(p.id)
		var kind := String(p.get("kind", ""))
		if kind in ["secret", "parking"]:
			continue
		var chip := _chip_new(id, kind, String(p.name))
		var glyph := String(GLYPH_OF.get(id, CHIP_GLYPH.get(chip, "shop")))
		var tier := 2 if kind in ["gift"] else 1
		var pos := Vector2(float(p.x), float(p.z))
		var dr := MapPlan.door(id)
		if dr != Vector3.ZERO:
			pos = Vector2(dr.x, dr.z)
		var area := _district_word(MapPlan.district(String(p.get("district", ""))))
		_add(id, _clean(String(p.name)), chip, glyph, pos, area, String(WHAT.get(id, "")), tier)
	# the ranch itself (the yard) and its chores
	var rr := MapPlan.ranch()
	var yard: Array = rr.get("yard", [])
	if yard.size() >= 2:
		_add("ranch_yard", "Big Head Ranch", "ranch", "ranch", Vector2(float(yard[0]), float(yard[1])), "Big Head Ranch",
			"Your ranch: the cabin, the animals and the fields.", 1)
	_add_tasks()


## The new map's kinds -> the chips of the map screen.
static func _chip_new(id: String, kind: String, nm: String) -> String:
	if id in FOOD_IDS or "Diner" in nm or "Cafe" in nm or "Bakery" in nm:
		return "food"
	match kind:
		"shop":
			return "shops"
		"fun", "xmas", "airport", "landmark", "park":
			return "fun"
		"civic", "work", "gift", "farm":
			return "work"
		"ruin", "wild":
			return "wild"
	return "fun"


## "Sleighway Motors (cars, trucks, tractor, trailers)" -> "Sleighway Motors"; keeps "(casino)"-style words short.
static func _clean(n: String) -> String:
	var cut := n.find(" (")
	if cut > 0 and n.length() > 26:
		return n.substr(0, cut)
	return n


# ------------------------------------------------------------------------------------------------ today's map
static func _build_today() -> void:
	var e := MapScreen.EXTENT
	_bounds = Rect2(-e, -e, e * 2.0, e * 2.0)
	var rr := MapBuilder.RANCH
	_areas.append({"name": "Big Head Ranch", "poly": PackedVector2Array([rr.position, Vector2(rr.end.x, rr.position.y), rr.end,
		Vector2(rr.position.x, rr.end.y)]), "kind": "ranch", "at": rr.get_center()})
	var ring := PackedVector2Array()
	for i in 97:
		ring.append(MapBuilder.loop_point(float(i) / 96.0 * TAU))
	_roads.append({"pts": ring, "rank": 0})
	_roads.append({"pts": PackedVector2Array([Vector2(MapBuilder.MAIN_FROM, 0), Vector2(MapBuilder.MAIN_TO, 0)]), "rank": 0})
	for sr: Array in MapBuilder.side_roads():
		var pts := PackedVector2Array()
		for q: Vector2 in sr[0]:
			pts.append(q)
		if pts.size() >= 2:
			_roads.append({"pts": pts, "rank": 2 if String(sr[2]) == "dirt" or float(sr[1]) < 7.0 else 1})
	var rows: Array = MapScreen.POIS + MapDense.pois + Poi.MAP_LABELS + Ext.places()
	for row: Array in rows:
		var nm := String(row[0])
		var pos: Vector2 = row[1]
		var kind := String(row[2])
		if kind == "town":
			_areas.append({"name": nm, "poly": PackedVector2Array(), "kind": "town", "at": pos})
			continue
		if kind == "street":
			_streets.append({"name": nm, "at": pos, "dir": Vector2.RIGHT})
			continue
		var chip := _chip_today(nm, kind)
		var glyph := _glyph_today(nm, chip)
		_add("t_" + nm.to_lower().replace(" ", "_"), nm, chip, glyph, pos, "", "", 1)
	_add_tasks()
	for p: Dictionary in _places:
		if String(p.area) == "":
			p.area = area_at(p.pos)


static func _chip_today(nm: String, kind: String) -> String:
	var l := nm.to_lower()
	if kind == "home":
		return "ranch"
	if "diner" in l or "cafe" in l or "bakery" in l or "freshmart" in l or "cocoa" in l:
		return "food"
	if kind == "shop":
		return "shops"
	if kind in ["fun", "xmas"]:
		return "fun"
	for w in ["mill", "lumber", "depot", "station", "auction", "post", "farm", "yard", "works"]:
		if w in l:
			return "work"
	for w in ["camp", "forest", "wood", "ridge", "meadow", "ruin", "cave", "lake", "river", "peak", "hill"]:
		if w in l:
			return "wild"
	return "fun"


static func _glyph_today(nm: String, chip: String) -> String:
	var l := nm.to_lower()
	for pair: Array in [["gas", "fuel"], ["motors", "garage"], ["auto", "garage"], ["garage", "garage"], ["clinic", "clinic"],
			["bank", "bank"], ["saving", "bank"], ["clothes", "clothes"], ["threads", "clothes"], ["chapel", "home"],
			["station", "airfield"], ["ruin", "ruins"]]:
		if String(pair[0]) in l:
			return String(pair[1])
	return String(CHIP_GLYPH.get(chip, "shop"))


## The task picker's rows (ranch chores, jobs, shops) on either map: chores and jobs join the list, a shop row lends
## its one line to the place it stands at.
static func _add_tasks() -> void:
	if new_map():
		_add_ranch_spots()
		return
	var tree := Engine.get_main_loop() as SceneTree
	var world: Node = tree.get_first_node_in_group("world") if tree else null
	var rows: Array = []
	rows = NavTasks.list(world)
	for t: Dictionary in rows:
		var pos: Vector2 = t.pos
		if not _bounds.has_point(pos) or pos == Vector2.ZERO:
			continue
		var g := String(t.group)
		var id := String(t.id)
		if g == "Shops":
			var sid := id.trim_prefix("shop_")
			var near := _near_place(pos, 40.0, String(t.title))
			if not near.is_empty():
				if String(near.what) == "":
					near.what = String(WHAT.get(sid, t.desc))
				near.task = id
				continue
			_add(id, String(t.title), "food" if sid in FOOD_IDS else "shops", String(GLYPH_OF.get(sid, "shop")), pos, "",
				String(WHAT.get(sid, t.desc)), 1)
		elif g == "Ranch chores":
			_add("task_" + id, String(t.title), "ranch", "ranch", pos, "", String(t.desc) + ".", 2)
			_places[-1].task = id
		elif g == "Jobs for money":
			_add("task_" + id, String(t.title), "work", "work", pos, "", String(t.desc) + ".", 1)
			_places[-1].task = id
		else:
			var near2 := _near_place(pos, 25.0, String(t.title))
			if not near2.is_empty():
				if String(near2.what) == "" and String(t.desc) != "":
					near2.what = String(t.desc) + "."
				continue
	for p: Dictionary in _places:
		if String(p.area) == "":
			p.area = area_at(p.pos)


## The new map's ranch: the yard's named spots (MapPlan.spots(), design 7.1) as near-zoom ranch pins.
static func _add_ranch_spots() -> void:
	var sp := MapPlan.spots()
	for row: Array in [["cabin_door", "Cabin", "home", "Your cabin: bed, stove and shelf."], ["barn_site", "Barn", "ranch", "The animals' barn."],
			["coop_site", "Chicken coop", "ranch", "Hens and eggs."], ["field_block_1", "Fields", "seeds", "Plant, water and harvest."],
			["woodlot", "Woodlot", "wild", "Chop firewood."], ["well", "Well", "ranch", "Water for the troughs."],
			["shed", "Shed", "tools", "Tools and the workbench."], ["mailbox", "Mailbox", "work", "Letters and orders."],
			["parking", "Ranch parking", "garage", "Park your cars here."]]:
		if sp.has(String(row[0])):
			var q: Vector3 = sp[String(row[0])]
			_add("ranch_" + String(row[0]), String(row[1]), "ranch", String(row[2]), Vector2(q.x, q.z), "Big Head Ranch", String(row[3]), 2)


## The place within r metres whose name shares a word with `title` ({} if none).
static func _near_place(pos: Vector2, r: float, title: String) -> Dictionary:
	var best: Dictionary = {}
	var bd := r
	var words: Array = []
	for w: String in title.to_lower().replace("'", " ").replace("&", " ").split(" ", false):
		if w.length() >= 4 and not w in ["shop", "store", "the"]:
			words.append(w)
	for p: Dictionary in _places:
		var d := (p.pos as Vector2).distance_to(pos)
		var nm := String(p.name).to_lower()
		var same := false
		for w: String in words:
			if nm.contains(w):
				same = true
		if d < bd and same:
			bd = d
			best = p
	return best


static func _add(id: String, nm: String, chip: String, glyph: String, pos: Vector2, area: String, what: String, tier: int) -> void:
	for p: Dictionary in _places:
		if String(p.name) == nm and (p.pos as Vector2).distance_to(pos) < 25.0:
			return   # the same place listed twice (two plug-in lists)
	_places.append({"id": id, "name": nm, "chip": chip, "glyph": glyph, "pos": pos, "area": area, "what": what,
		"tier": tier, "task": ""})
