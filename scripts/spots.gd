class_name Spots
extends RefCounted
## One lookup of named spots for the story, the chores and the guide arrow (docs/full/GAME_DESIGN.md, 7.1 and
## 18.4). Story data never holds numbers: it says "cabin_door", "hb_gate", "diner_door" and asks here.
## STEP 0 STUB (design seat, 2026-11-11): the ranch and shop spots point at TODAY's map so callers get a sane
## place; spots of places that do not exist yet (Hollowbrook, the airfield, Starfall ...) are not known.
## Owner from here on: the map builder. Place seats add their own spots with Spots.put() in their build().

## Every spot id the design names. Ranch first (7.1), then the valley (18.4).
const IDS: Array[String] = [
	"gate", "mailbox", "cabin_door", "cabin_bed", "cabin_stove", "cabin_shelf", "toolbox", "roof_hole_1", "roof_hole_2",
	"well", "shed", "saw_bench", "woodpile", "barn_site", "barn_stall_3", "coop_site", "coop_gap_1", "coop_gap_2",
	"coop_gap_3", "field_block_1", "woodlot", "far_meadow", "porch_chair", "parking",
	"hb_gate", "hb_school", "hb_workshop", "hb_tower", "hb_square", "air_office", "air_hangar3", "air_strip",
	"sf_strip", "sf_kitchen", "sf_hall", "sf_workshop", "sf_gate", "hide_road_gate", "meadows_sign", "ridge_sign",
	"outfitters", "market_ramp", "butcher_door", "diner_door", "mill_door", "post_board", "dealer_lot", "gym_ring",
]

static var _t: Dictionary = {}
static var _filled := false


## Will: give the world position of a named spot. Built by: the map builder (ranch, shops) and each place
## seat (its own spots, through put()). Any PC. Callers may assume: a Vector3 on the ground; Vector3.ZERO
## for a spot nobody has placed yet - ask has() first when that matters.
static func at(id: String) -> Vector3:
	_fill()
	var v: Variant = _t.get(id)
	return v if v is Vector3 else Vector3.ZERO


## Will: say whether a spot has a real position yet. Any PC. Callers may assume: false for unknown ids.
static func has(id: String) -> bool:
	_fill()
	return _t.has(id)


## Will: set or move a spot (a place seat calls this for its own spots when the world is built; the same
## numbers on every PC). Callers may assume: the newest call wins.
static func put(id: String, pos: Vector3) -> void:
	_fill()
	if id != "":
		_t[id] = pos


static func _shop_door(shop: String) -> Vector3:
	var sp: Array = MapBuilder.SHOP_SPOTS.get(shop, [])
	if sp.size() < 3:
		return Vector3.ZERO
	return Vector3(float(sp[0]), 0.0, float(sp[1]) + float(sp[2]) * 5.0)


static func _fill() -> void:
	if _filled:
		return
	_filled = true
	# --- map seat --- on the new map every spot of the design comes from the plan (data/map_plan.json, "spots")
	if MapPlan.on():
		var all := MapPlan.spots()
		var only := MapPlan.yard_rect()
		for id: String in all:
			var p: Vector3 = all[id]
			if Settings.cl_yard and not only.has_point(Vector2(p.x, p.z)):
				continue   # --newmap --yard: has() is false for every spot outside the test world
			_t[id] = p
		return
	# --- end map seat ---
	_t = RanchSpots.today_spots()   # --- map seat --- one table of the ranch spots (RanchSpots), the same on both maps
	if Settings.cl_yard:   # --- yard --- the test world has no town: has() is false for every spot outside the ranch
		return
	for pair: Array in [["diner_door", "diner"], ["market_ramp", "livestock"], ["post_board", "post"], ["dealer_lot", "dealer"]]:
		var p := _shop_door(String(pair[1]))
		if p != Vector3.ZERO:
			_t[String(pair[0])] = p


## Rule checks (empty = pass).
static func selftest() -> Array:
	var bad: Array = []
	var seen := {}
	for id: String in IDS:
		if id == "" or seen.has(id):
			bad.append("spots: empty or doubled id '%s'" % id)
		seen[id] = true
	for id: String in ["gate", "cabin_door", "cabin_bed", "well", "barn_site", "coop_site", "diner_door", "market_ramp"]:
		if not has(id):
			bad.append("spots: '%s' has no position" % id)
	if at("no such spot") != Vector3.ZERO or has("no such spot"):
		bad.append("spots: an unknown id must be Vector3.ZERO and has() false")
	put("_selftest", Vector3(1, 2, 3))
	if at("_selftest") != Vector3(1, 2, 3):
		bad.append("spots: put() then at() must give the same place")
	_t.erase("_selftest")
	return bad
