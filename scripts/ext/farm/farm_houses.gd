class_name FarmHouses
extends RefCounted
## Farm seat: animal houses. An animal lives in a HOUSE: a fenced yard with a hut, a feed trough, a water trough
## and a gate, built and placed by the players (a staged structure of the build seat, BuildDefs.STRUCTS rows
## "hen_house", "pig_house", "stock_shed", "cow_shed"). The pens the ranch map still has (RanchSpots.PENS: the old
## coop, and - until the run-down start drops them - the pasture and the pig pen) are houses too, with fixed places.
##
## House ids: a fixed pen keeps its pen id ("chicken", "cow", "pig"); a built house is "s<site id>".
## Feed lives in Game.troughs[id] (fed until, in game hours - as before), water in FarmHouses.water[id];
## both are host-decided, saved and sent to late joiners (water travels in the farm seat's state).
## An animal row says where it is: "house" (id, "" = the pen of its kind, as old rows mean it) and
## "at": "house" | "market" | "crate:<n>" | "deliver" | "lead:<peer>" | "veh:<name>".

const DAY_H := 24.0
const FILL_FOR := 6             # one sack / one bucket lasts a day for this many animals
const REACH := 4.5              # how far from a trough / nest box a player may stand (the host adds lag)
const LAG := 2.0

## Built houses: structure id -> what lives there (kinds of Defs.FULL_ANIMALS "house") and how many.
const BUILT := {
	"hen_house": {"takes": ["coop"], "cap": 12, "label": "chicken house"},
	"pig_house": {"takes": ["pig"], "cap": 6, "label": "pig house"},
	"stock_shed": {"takes": ["small"], "cap": 8, "label": "small-stock shed"},
	"cow_shed": {"takes": ["cow"], "cap": 6, "label": "cow shed"},
}
## The fixed pens of the map (any other pen id takes everything).
const FIXED := {
	"chicken": {"takes": ["coop"], "label": "coop"},
	"cow": {"takes": ["cow", "small", "stable"], "label": "pasture"},
	"pig": {"takes": ["pig"], "label": "pig pen"},
}

static var water: Dictionary = {}      # house id -> watered until (game hours)
static var pump: Dictionary = {}       # house id -> true: a hand pump keeps the water full
static var _test_pos: Dictionary = {}  # selftest: peer -> Vector3


# ------------------------------------------------------------------ which houses exist
static func is_fixed(id: String) -> bool:
	if StartExt.ON and StartExt.on and id != "chicken":   # --- start seat --- a run-down ranch has no pens: only Grandpa's coop
		return false
	return RanchSpots.PENS.has(id)


static func site_of(id: String) -> Dictionary:
	if not id.begins_with("s") or not id.substr(1).is_valid_int():
		return {}
	var s := BuildExt.site_by_id(id.substr(1).to_int())
	if s.is_empty() or not BUILT.has(String(s.get("t", ""))) or not BuildExt.site_done(s):
		return {}
	return s


static func exists(id: String) -> bool:
	return is_fixed(id) or not site_of(id).is_empty()


## Every house on the ranch right now: the fixed pens first, then the built ones in building order.
static func ids() -> Array:
	var out: Array = RanchSpots.PENS.keys()
	if StartExt.ON and StartExt.on:   # --- start seat --- (only Grandpa's coop on a run-down ranch)
		out = ["chicken"]
	for s: Dictionary in BuildExt.sites:
		if BUILT.has(String(s.get("t", ""))) and BuildExt.site_done(s):
			out.append("s%d" % int(s.id))
	return out


static func label(id: String) -> String:
	if is_fixed(id):
		return String(FIXED.get(id, {}).get("label", Game.pen_name(id)))
	var s := site_of(id)
	return String(BUILT[String(s.t)].label) if not s.is_empty() else "house"


static func takes_list(id: String) -> Array:
	if is_fixed(id):
		return FIXED.get(id, {}).get("takes", ["coop", "pig", "small", "cow", "stable"])
	var s := site_of(id)
	return BUILT[String(s.t)].takes if not s.is_empty() else []


static func cap(id: String) -> int:
	if is_fixed(id):
		return Game.PEN_CAP + BuildExt.pen_bonus(id)
	var s := site_of(id)
	return int(BUILT[String(s.t)].cap) if not s.is_empty() else 0


## The kind of house a species needs ("coop", "pig", "small", "cow", "stable", "hive").
static func kind_of(type: String) -> String:
	var row: Dictionary = Defs.FULL_ANIMALS.get(type, {})
	if row.has("house"):
		return String(row.house)
	match String(Defs.animal(type).get("pen", "cow")):
		"chicken":
			return "coop"
		"pig":
			return "pig"
	return "cow"


static func is_bird(type: String) -> bool:
	return kind_of(type) == "coop"


static func takes(id: String, type: String) -> bool:
	return takes_list(id).has(kind_of(type))


## What to build for a species: "a chicken house".
static func needs_text(type: String) -> String:
	for tid: String in BUILT:
		if (BUILT[tid].takes as Array).has(kind_of(type)):
			return Defs.an(String(BUILT[tid].label))
	return "a house"


# ------------------------------------------------------------------ where a house is
static func _xf(s: Dictionary) -> Transform3D:
	var x := BuildRules.site_x(s)
	var z := BuildRules.site_z(s)
	return Transform3D(Basis(Vector3.UP, float(int(s.get("r", 0))) * PI * 0.5), Vector3(x, MapBuilder.height(x, z), z))


static func _spot(id: String, key: String) -> Vector3:
	if id == "chicken" and StartExt.ON and StartExt.on:   # --- start seat --- troughs, nest box, gate of Grandpa's coop model
		var cp := StartExt.coop_spot(key)
		if cp != Vector3.INF:
			return cp
	var s := site_of(id)
	if not s.is_empty():
		var v: Vector2 = FarmHouseParts.spots(String(s.t))[key]
		return _xf(s) * Vector3(v.x, 0.0, v.y)
	var r: Rect2 = RanchSpots.PENS.get(id, Rect2())
	match key:
		"feed":
			return Vector3(r.position.x + 2.0, 0.0, r.position.y + 1.4)
		"water":
			return Vector3(r.position.x + 5.0, 0.0, r.position.y + 1.4)
		"nest":
			return Vector3(r.end.x - 3.6, 0.0, r.end.y - 1.6)
		"gate":
			return Vector3(r.get_center().x, 0.0, r.position.y)
		"sign":
			return Vector3(r.position.x + 1.0, 0.0, r.position.y - 0.4)
	return Vector3(r.get_center().x, 0.0, r.get_center().y)


## The ground the animals of this house walk on (world, axis-aligned: houses turn in quarter turns).
static func yard(id: String) -> Rect2:
	if id == "chicken" and StartExt.ON and StartExt.on:   # --- start seat --- the run of Grandpa's coop model
		return StartExt.coop_yard()
	var s := site_of(id)
	if s.is_empty():
		return RanchSpots.PENS.get(id, Rect2())
	var y: Rect2 = FarmHouseParts.spots(String(s.t)).yard
	var xf := _xf(s)
	var a := xf * Vector3(y.position.x, 0.0, y.position.y)
	var b := xf * Vector3(y.end.x, 0.0, y.end.y)
	return Rect2(minf(a.x, b.x), minf(a.z, b.z), absf(a.x - b.x), absf(a.z - b.z))


static func feed_pos(id: String) -> Vector3:
	return _spot(id, "feed")


static func water_pos(id: String) -> Vector3:
	return _spot(id, "water")


static func nest_pos(id: String) -> Vector3:
	return _spot(id, "nest")


static func gate_pos(id: String) -> Vector3:
	return _spot(id, "gate")


static func center(id: String) -> Vector3:
	var y := yard(id)
	var c := y.get_center()
	return Vector3(c.x, MapBuilder.height(c.x, c.y) if Game.is_inside_tree() else 0.0, c.y)


## Where the animals stand to eat: [the trough, a spot beside it inside the yard].
static func eat_spot(id: String) -> Array:
	var f := feed_pos(id)
	var y := yard(id)
	var c := y.get_center()
	var to := Vector3(c.x - f.x, 0.0, c.y - f.z)
	if is_fixed(id):
		to = Vector3(0, 0, 1)
	var side := to.normalized() if to.length() > 0.01 else Vector3(0, 0, 1)
	# along the axis that points most towards the middle of the yard
	side = Vector3(signf(side.x), 0, 0) if absf(side.x) > absf(side.z) else Vector3(0, 0, signf(side.z))
	return [f, side]


# ------------------------------------------------------------------ who lives where
## The house an animal lives in, "" when it has none (at the market, in a crate, or its house is gone).
static func house_of(a: Dictionary) -> String:
	var at := String(a.get("at", "house"))
	if at != "house" and at != "deliver":
		return ""
	var h := String(a.get("house", ""))
	if h == "":
		h = Game.pen_of(String(a.get("type", "")))
	return h if exists(h) else ""


static func count_in(id: String) -> int:
	var n := 0
	for a: Dictionary in Game.animals:
		if house_of(a) == id:
			n += 1
	return n


static func room(id: String) -> int:
	return maxi(0, cap(id) - count_in(id))


## The nearest house with room for this species (within `radius` of `near`; radius <= 0: anywhere). "" = none.
static func pick_for(type: String, near: Vector3 = Vector3.ZERO, radius: float = 0.0) -> String:
	var best := ""
	var best_d := INF
	for id: String in ids():
		if not takes(id, type) or room(id) <= 0:
			continue
		var c := center(id)
		var d := Vector2(c.x - near.x, c.z - near.z).length()
		if radius > 0.0 and d > radius:
			continue
		if d < best_d:
			best_d = d
			best = id
	return best


## Room for this species on the whole ranch (animals on their way count as housed already).
static func room_for(type: String) -> int:
	var n := 0
	for id: String in ids():
		if takes(id, type):
			n += room(id)
	return n


# ------------------------------------------------------------------ feed and water
static func feed_until(id: String) -> float:
	return float(Game.troughs.get(id, 0.0))


## A fixed pen nobody has watered yet counts as full (old saves, and the pens of the first playtest map).
static func water_until(id: String) -> float:
	if pump.has(id):
		return INF
	return Game._num(water.get(id), INF if is_fixed(id) else 0.0)


static func fed(id: String, now: float) -> bool:
	return feed_until(id) > now


static func watered(id: String, now: float) -> bool:
	return water_until(id) > now


## Fed and watered: the animals of this house lay, give milk, grow and breed.
static func content_house(id: String, now: float) -> bool:
	return id != "" and fed(id, now) and watered(id, now)


static func content(a: Dictionary, now: float) -> bool:
	return content_house(house_of(a), now)


## How long one sack / one bucket lasts in this house (hours): a day for up to six animals, less for more.
static func fill_hours(id: String) -> float:
	return DAY_H * minf(1.0, float(FILL_FOR) / float(maxi(1, count_in(id))))


## Sacks / buckets it takes to fill the house for a whole day right now.
static func fills_needed(id: String) -> int:
	return maxi(1, int(ceil(float(count_in(id)) / float(FILL_FOR))))


## Host: one more sack (feed = true) or bucket in the trough. Returns false when it is full already.
static func add_fill(id: String, is_feed: bool, now: float) -> bool:
	var until := feed_until(id) if is_feed else water_until(id)
	if until > now + DAY_H - 0.5:
		return false
	var v := minf(now + DAY_H, maxf(until, now) + fill_hours(id))
	if is_feed:
		Game.troughs[id] = v
	else:
		water[id] = v
	return true


## 0 = empty, 1 = some, 2 = full for the day (what the trough shows).
static func level(id: String, is_feed: bool, now: float) -> int:
	var until := feed_until(id) if is_feed else water_until(id)
	if until <= now:
		return 0
	return 2 if until > now + DAY_H * 0.45 else 1


## "full until tomorrow morning" / "enough for 5 hours" / "empty".
static func level_text(id: String, is_feed: bool, now: float) -> String:
	var until := feed_until(id) if is_feed else water_until(id)
	if until == INF:
		return "always full (pump)"
	var left := until - now
	if left <= 0.0:
		return "empty"
	if left > DAY_H - 1.0:
		return "full for a day"
	return "enough for %d h" % maxi(1, int(round(left)))


# ------------------------------------------------------------------ host: reach
static func peer_pos(peer: int) -> Vector3:
	if _test_pos.has(peer):
		return _test_pos[peer]
	var n: Node3D = Game._player_node(peer) if Game.is_inside_tree() else null
	return n.global_position if n != null else Vector3.INF


static func in_reach(peer: int, pos: Vector3, reach: float = REACH) -> bool:
	var at := peer_pos(peer)
	return at != Vector3.INF and Vector2(at.x - pos.x, at.z - pos.z).length() <= reach + LAG


## Near any part of the house (its yard grown by `grow` metres).
static func near_house(peer: int, id: String, grow: float = 3.0) -> bool:
	var at := peer_pos(peer)
	return at != Vector3.INF and yard(id).grow(grow + LAG).has_point(Vector2(at.x, at.z))


# ------------------------------------------------------------------ state (water and pumps; feed is Game.troughs)
static func state() -> Dictionary:
	var w := {}
	for id: String in water:
		if exists(id):
			w[id] = snappedf(float(water[id]), 0.01)
	var p: Array = []
	for id: String in pump:
		if exists(id):
			p.append(id)
	return {"w": w, "p": p}


static func apply_state(d: Dictionary) -> void:
	water = {}
	pump = {}
	var w: Variant = d.get("w")
	if w is Dictionary:
		for k: Variant in (w as Dictionary):
			var v: Variant = (w as Dictionary)[k]
			if k is String and (k as String).length() <= 12 and (v is float or v is int) and is_finite(float(v)) and water.size() < 64:
				water[String(k)] = clampf(float(v), 0.0, 100000000.0)
	var p: Variant = d.get("p")
	if p is Array:
		for k: Variant in (p as Array):
			if k is String and (k as String).length() <= 12 and pump.size() < 64:
				pump[String(k)] = true


## Host, when the houses changed (one was finished or taken down): a new house starts with empty troughs,
## and timers of houses that are gone are dropped. Returns true when something changed.
static func tidy() -> bool:
	var changed := false
	var live := ids()
	for id: String in live:
		if is_fixed(id):
			continue
		if not Game.troughs.has(id):
			Game.troughs[id] = 0.0
			changed = true
		if not water.has(id):
			water[id] = 0.0
			changed = true
	for id: Variant in Game.troughs.keys():
		if not live.has(String(id)):
			Game.troughs.erase(id)
			changed = true
	for id: Variant in water.keys():
		if not live.has(String(id)):
			water.erase(id)
			pump.erase(id)
			changed = true
	return changed
