class_name TuningExt
extends RefCounted
## Feature seat "tuning": the tuning garage "Tinsel & Torque" - upgrades and looks for every car.
## This file is the board: the price list, the host rules, the saved state and the test/screenshot helpers.
## The building is scripts/ext/tuning/tuning_garage.gd, the pad + camera is tuning_bay.gd, the screen is
## tuning_screen.gd. The game calls these functions through scripts/ext/ext.gd (class Ext).
## Everything here must give the SAME result on every player's PC (no randomness without a fixed seed).

## false = the game behaves exactly as if this feature did not exist. Set true when it works.
const ON := true

const SHOP := "Tinsel & Torque"
const ZONE := Rect2(240.0, 174.0, 48.0, 38.0)
const PAD := Vector2(253.0, 193.0)   # middle of the gold ring (x, z)
const PAD_R := 3.4
const CAR_NEAR := 9.0       # host: the car must stand this close to the ring
const PLAYER_NEAR := 16.0   # host: and the player who pays must be this close
const PAINT_PRICE := 5000   # cents, same as the old paint job
const MAX_CARS := 24        # most cars the board remembers (keeps the saved state small)

## Paint colours. The host only accepts a number from this list. Number 0 gives the factory paint back.
const PALETTE: Array[String] = [
	"#ffffff", "#c8372d", "#8f1d2c", "#e07b39", "#e3b23c", "#f2e8cf", "#3e7a55", "#1f5c4a",
	"#7fb8a4", "#2f6fb0", "#1e2f55", "#7fc4e8", "#6b4a9c", "#e58fb1", "#8a8f98", "#2b2d33",
]
const PAINT_NAMES: Array[String] = [
	"Factory paint", "Holly red", "Cranberry", "Pumpkin pie", "Honey gold", "Eggnog cream", "Pine green", "Spruce",
	"Frosted mint", "Sleigh blue", "Midnight", "Ice blue", "Sugar plum", "Candy pink", "Tinsel steel", "Lump of coal",
]

## New parts that live on this board. The older parts (engine, tyres, suspension, cargo, festive kit) stay in
## the vehicle's own "up" list and are sold here through the very same host code as before.
## Every part is bought one step at a time; prices are whole cents.
const PARTS := {
	"turbo": {"name": "Turbo", "levels": [
		{"label": "Snowblower turbo (+8% power)", "price": 90000},
		{"label": "Twin blizzard turbo (+16% power)", "price": 190000},
		{"label": "Avalanche turbo (+25% power)", "price": 340000}]},
	"gearbox": {"name": "Gearbox", "levels": [
		{"label": "Short-shift gearbox (+5% top speed)", "price": 70000},
		{"label": "Rally gearbox (+10% top speed)", "price": 150000},
		{"label": "Sleigh-race gearbox (+15% top speed)", "price": 280000}]},
	"weight": {"name": "Weight", "levels": [
		{"label": "Strip the back seats (4% lighter)", "price": 60000},
		{"label": "Light panels (8% lighter)", "price": 140000},
		{"label": "Feather build (12% lighter)", "price": 260000}]},
	"brakes": {"name": "Brakes", "levels": [
		{"label": "Sport brake pads (stops 15% harder)", "price": 50000},
		{"label": "Big vented discs (stops 30% harder)", "price": 110000},
		{"label": "Race brakes (stops 45% harder)", "price": 200000}]},
}
const PART_ORDER: Array[String] = ["brakes", "turbo", "gearbox", "weight"]
const BRAKE_MULT := [1.0, 1.15, 1.30, 1.45]
const TURBO_ENGINE := [1.0, 1.08, 1.16, 1.25]
const TURBO_TOP := [1.0, 1.02, 1.04, 1.06]
const GEAR_ENGINE := [1.0, 1.03, 1.06, 1.09]
const GEAR_TOP := [1.0, 1.05, 1.10, 1.15]
const WEIGHT_MASS := [1.0, 0.96, 0.92, 0.88]

## Host truth, saved and sent to everyone: vehicle name -> {part id -> level}. Only bought parts are listed.
static var cars: Dictionary = {}


# ============================================================================== board
## Ground kept flat and free of forest: Array of Rect2 (x, z, width, depth) in metres.
static func flat_rects() -> Array:
	if MapPlan.rehoused("tuning"):   # --- rh1 seat --- the plan's pad is level
		return []
	return [ZONE]


## --- rh1 seat --- the middle of the gold ring in the world (today's PAD on today's map, on its pad on the new one).
static func pad_world() -> Vector2:
	var w := MapPlan.from_today("tuning", Vector3(PAD.x, 0.0, PAD.y))
	return Vector2(w.x, w.z)


## Extra roads: none - the forecourt is its own slab and touches East Avenue directly.
static func roads() -> Array:
	return []


## Names on the paper map: rows [name, Vector2(x, z), kind].
static func places() -> Array:
	var c := MapPlan.from_today("tuning", Vector3(262.0, 0.0, 193.0))   # --- rh1 seat ---
	return [[SHOP + " Tuning", Vector2(c.x, c.z), "shop"]]


static func height_offset(_x: float, _z: float) -> float:
	return 0.0


## Build the place. Called once per world, after the base map. root is the World node.
static func build(root: Node3D) -> void:
	TuningGarage.build(root)
	var bay := TuningBay.new()
	bay.name = "TuningBay"
	root.add_child(bay)


# ============================================================================== price list helpers
## Everything the screen offers, in order: rows {id, name, kind}. kind is "paint", "legacy" (the older
## upgrade list in Defs.UPGRADES) or "part" (PARTS above).
static func categories() -> Array:
	var out: Array = [{"id": "paint", "name": "Paint", "kind": "paint"}]
	for id in Defs.UPGRADE_ORDER:
		if Defs.UPGRADES.has(id):
			out.append({"id": id, "name": String(Defs.UPGRADES[id].name), "kind": "legacy"})
	for id in PART_ORDER:
		out.append({"id": id, "name": String(PARTS[id].name), "kind": "part"})
	return out


## The steps of one part: rows {label, price}. Empty for an unknown part.
static func levels_of(part: String) -> Array:
	if Defs.UPGRADES.has(part):
		return Defs.UPGRADES[part].levels
	if PARTS.has(part):
		return PARTS[part].levels
	return []


## Which step a car has now (0 = stock).
static func level(vname: String, part: String) -> int:
	if Defs.UPGRADES.has(part):
		return clampi(int(Game.vehicle_upgrades(vname).get(part, 0)), 0, levels_of(part).size())
	if PARTS.has(part):
		return clampi(int((cars.get(vname, {}) as Dictionary).get(part, 0)), 0, levels_of(part).size())
	return 0


static func row_of(vname: String) -> Dictionary:
	for v in Game.vehicles:
		if v is Dictionary and String(v.get("name", "")) == vname:
			return v
	return {}


## The handling numbers of a car type with the given old upgrades ("up") and board parts ("tune").
## Same sums as Vehicle.apply_upgrades (the in-world test compares the two), then the board parts on top.
static func tuned_def(vtype: String, up: Dictionary, tune: Dictionary) -> Dictionary:
	if not Defs.VEHICLES.has(vtype):
		return {}
	var d: Dictionary = (Defs.VEHICLES[vtype] as Dictionary).duplicate(true)
	var e := clampi(int(up.get("engine", 0)), 0, 2)
	d.engine = float(d.engine) * [1.0, 1.18, 1.38][e]
	d.top_speed = float(d.top_speed) * [1.0, 1.07, 1.15][e]
	var t := clampi(int(up.get("tires", 0)), 0, 2)
	d.grip = float(d.grip) * [1.0, 1.08, 1.15][t]
	d.rear_grip = float(d.rear_grip) * [1.0, 1.08, 1.15][t]
	var surf: Dictionary = (d.get("surf", {}) as Dictionary).duplicate()
	surf["snow"] = float(surf.get("snow", 1.0)) * [1.0, 1.2, 1.4][t]
	surf["ice"] = float(surf.get("ice", 1.0)) * [1.0, 1.25, 1.8][t]
	d["surf"] = surf
	d["stab_mult"] = [1.0, 1.5, 2.1][clampi(int(up.get("suspension", 0)), 0, 2)]
	apply_perf(d, tune)
	return d


## Put the board parts on top of a handling sheet (changes d in place). Also used on the real car.
static func apply_perf(d: Dictionary, tune: Dictionary) -> void:
	var tu := clampi(int(tune.get("turbo", 0)), 0, 3)
	var gb := clampi(int(tune.get("gearbox", 0)), 0, 3)
	var wt := clampi(int(tune.get("weight", 0)), 0, 3)
	d["engine"] = float(d.get("engine", 0.0)) * TURBO_ENGINE[tu] * GEAR_ENGINE[gb]
	d["top_speed"] = float(d.get("top_speed", 0.0)) * TURBO_TOP[tu] * GEAR_TOP[gb]
	d["mass"] = float(d.get("mass", 1000.0)) * WEIGHT_MASS[wt]
	# brakes: the car code has no brake number on its sheet, so TuningBay adds the extra stopping force itself
	d["_tun_brake"] = BRAKE_MULT[clampi(int(tune.get("brakes", 0)), 0, 3)]


## A short text that changes whenever the performance parts of a car change ("" = none fitted).
static func perf_sig(vname: String) -> String:
	var t: Dictionary = cars.get(vname, {})
	var tu := int(t.get("turbo", 0))
	var gb := int(t.get("gearbox", 0))
	var wt := int(t.get("weight", 0))
	var br := int(t.get("brakes", 0))
	return "" if tu + gb + wt + br == 0 else "%d.%d.%d.%d" % [tu, gb, wt, br]


## Four easy numbers (0..1) for the bar chart on the screen.
static func stats(d: Dictionary) -> Dictionary:
	if d.is_empty():
		return {"power": 0.0, "speed": 0.0, "grip": 0.0, "snow": 0.0, "brake": 0.0}
	var caps := _caps()
	var surf: Dictionary = d.get("surf", {})
	var grip := (float(d.get("grip", 1.0)) + float(d.get("rear_grip", 1.0))) * 0.5
	return {
		"power": clampf(float(d.get("engine", 0.0)) / maxf(float(d.get("mass", 1000.0)), 1.0) / caps.power, 0.0, 1.0),
		"speed": clampf(float(d.get("top_speed", 0.0)) / caps.speed, 0.0, 1.0),
		"grip": clampf(grip / caps.grip, 0.0, 1.0),
		"snow": clampf(grip * float(surf.get("snow", 1.0)) / caps.snow, 0.0, 1.0),
		"brake": clampf(float(d.get("_tun_brake", 1.0)) / 1.6, 0.0, 1.0),
	}


static var _caps_cache: Dictionary = {}


## The best value any fully tuned car can reach - the right end of each bar.
static func _caps() -> Dictionary:
	if not _caps_cache.is_empty():
		return _caps_cache
	var c := {"power": 0.001, "speed": 0.001, "grip": 0.001, "snow": 0.001}
	var full_up := {"engine": 2, "tires": 2, "suspension": 2}
	var full_tune := {"turbo": 3, "gearbox": 3, "weight": 3}
	for vtype in Defs.VEHICLES:
		var d := tuned_def(String(vtype), full_up, full_tune)
		var surf: Dictionary = d.get("surf", {})
		var grip := (float(d.get("grip", 1.0)) + float(d.get("rear_grip", 1.0))) * 0.5
		c.power = maxf(c.power, float(d.get("engine", 0.0)) / maxf(float(d.get("mass", 1000.0)), 1.0))
		c.speed = maxf(c.speed, float(d.get("top_speed", 0.0)))
		c.grip = maxf(c.grip, grip)
		c.snow = maxf(c.snow, grip * float(surf.get("snow", 1.0)))
	_caps_cache = c
	return c


# ============================================================================== host
## Host only. Why this player may NOT tune this car right now ("" = all good).
static func refuse(peer: int, vname: String) -> String:
	if vname == "" or not Game._vehicle_exists(vname):
		return "That car is not known here."
	var car := Game._vehicle_node(vname)
	if car == null or Vector2(car.global_position.x, car.global_position.z).distance_to(pad_world()) > CAR_NEAR:   # --- rh1 seat ---
		return "Park the car on the gold ring at %s first." % SHOP
	var p := Game._player_node(peer)
	if p == null or Vector2(p.global_position.x, p.global_position.z).distance_to(pad_world()) > PLAYER_NEAR:
		return "You have to be at %s for that." % SHOP
	var seated: Array = Game.seats.get(vname, [])
	if not seated.has(peer):
		return "Only somebody sitting in the car can tune it."
	return ""


## Host only. A player asked for something: Game.request("tuning_buy", [car name, part, number]).
## part "paint": number = colour in PALETTE. Any other part: number = the step wanted (always the next one).
static func handle(peer: int, action: String, args: Array) -> bool:
	if not action.begins_with("tuning_"):
		return false
	if action == "tuning_buy":
		_buy(peer, args)
	return true


static func _buy(peer: int, args: Array) -> void:
	var vname := Game._str_arg(args, 0)
	var part := Game._str_arg(args, 1)
	if vname == "" or part == "":
		return
	var no := refuse(peer, vname)
	if no != "":
		Game._toast_to(peer, no)
		return
	if part == "paint":
		_buy_paint(peer, vname, Game._int_arg(args, 2, 0, PALETTE.size() - 1))
		return
	var levels := levels_of(part)
	if levels.is_empty():
		return
	var want := Game._int_arg(args, 2, 1, levels.size())
	var lvl := level(vname, part)
	if want < 1:
		return
	if lvl >= levels.size():
		Game._toast_to(peer, "That's already fully upgraded!")
		return
	if want != lvl + 1:
		return
	var price := int(levels[lvl].price)
	if Game.wallet < price:
		Game._toast_to(peer, "Not enough money (%s)." % Defs.money(price))
		return
	Game.wallet -= price
	if Defs.UPGRADES.has(part):
		# the older list: kept in the vehicle row, sent with the game's own message
		var up := Game.vehicle_upgrades(vname).duplicate()
		up[part] = lvl + 1
		if Net.is_online():
			Game._sync_upgrades.rpc(vname, up)
		Game._sync_upgrades(vname, up)
	else:
		var t: Dictionary = (cars.get(vname, {}) as Dictionary).duplicate()
		t[part] = lvl + 1
		cars[vname] = t
		Game.ext_sync("tuning")
	Game._add_xp(5)
	Game._announce("%s tuned a car at %s: %s" % [Net.player_name(peer), SHOP, String(levels[lvl].label).split(" (")[0]])
	Game._mark("econ")


static func _buy_paint(peer: int, vname: String, idx: int) -> void:
	if idx < 0:
		return
	var col := PALETTE[idx]
	var row := row_of(vname)
	var now := String(row.get("color", ""))
	if Color.html_is_valid(now) and Color(now).is_equal_approx(Color(col)):
		Game._toast_to(peer, "The car already has that colour.")
		return
	if Game.wallet < PAINT_PRICE:
		Game._toast_to(peer, "A paint job costs %s." % Defs.money(PAINT_PRICE))
		return
	Game.wallet -= PAINT_PRICE
	row["color"] = col
	if Net.is_online():
		Game._sync_paint.rpc(vname, col)
	Game._sync_paint(vname, col)
	Game._toast_to(peer, "Fresh paint: %s. Looking sharp!" % PAINT_NAMES[idx])
	Game._mark("econ")


## Host only: forget cars that were sold or replaced. Returns true when something was removed.
static func prune() -> bool:
	var gone: Array = []
	for vname in cars:
		if not Game._vehicle_exists(String(vname)):
			gone.append(vname)
	for vname in gone:
		cars.erase(vname)
	return not gone.is_empty()


# ============================================================================== saved state
## The order of the numbers in a saved car row. Only ever ADD at the end (old saves must still load).
const STATE_ORDER: Array[String] = ["turbo", "gearbox", "weight", "brakes"]


## The highest number a board part can have.
static func part_max(part: String) -> int:
	return (PARTS[part].levels as Array).size() if PARTS.has(part) else 0


## Host state as plain JSON-safe values. Saved with the game and sent to friends who join late.
## Kept tiny: one short row of numbers per tuned car, in STATE_ORDER, zeros at the end left out.
static func state() -> Dictionary:
	var out := {}
	for vname in cars:
		var t: Dictionary = cars[vname]
		var row: Array = []
		for part in STATE_ORDER:
			row.append(int(t.get(part, 0)))
		while not row.is_empty() and int(row[-1]) == 0:
			row.pop_back()
		if not row.is_empty():
			out[vname] = row
	return {"cars": out}


## Take a state from a save file or from the host. {} = brand-new game. Never trusted: every name and
## number is checked (numbers come back from a save as floats), anything odd is dropped.
static func apply_state(d: Dictionary) -> void:
	var clean := {}
	var src: Variant = d.get("cars", {})
	if src is Dictionary:
		for k in src:
			if clean.size() >= MAX_CARS:
				break
			if not (k is String) or (k as String).length() == 0 or (k as String).length() > 32:
				continue
			var row: Variant = src[k]
			if not (row is Array):
				continue
			var t := {}
			for i in mini((row as Array).size(), STATE_ORDER.size()):
				var v: Variant = row[i]
				if v is int or v is float:
					var n := clampi(int(v), 0, part_max(STATE_ORDER[i]))
					if n > 0:
						t[STATE_ORDER[i]] = n
			if not t.is_empty():
				clean[k] = t
	cars = clean


# ============================================================================== tests + screenshots
## Rule checks that need no world. Returns the list of failures (empty = all good).
static func selftest() -> Array:
	var bad: Array = []
	if PALETTE.size() != PAINT_NAMES.size():
		bad.append("palette and paint names differ in length")
	for c in PALETTE:
		if not Color.html_is_valid(c) or c != c.to_lower() or c.length() != 7:
			bad.append("palette colour %s is not a plain #rrggbb" % c)
	if not ZONE.has_point(PAD) or PAD.x - PAD_R < ZONE.position.x + 3.0:
		bad.append("pad is not inside the zone")
	for cat in categories():
		var id := String(cat.id)
		if cat.kind == "paint":
			continue
		var lv := levels_of(id)
		if lv.is_empty():
			bad.append("part %s has no steps" % id)
		for step in lv:
			if typeof(step.price) != TYPE_INT or int(step.price) <= 0 or String(step.label) == "":
				bad.append("part %s has a bad price or label" % id)
	for id in PART_ORDER:
		if not PARTS.has(id) or Defs.UPGRADES.has(id):
			bad.append("part %s is missing or clashes with an older upgrade" % id)
		elif (PARTS[id].levels as Array).size() != 3:
			bad.append("part %s should have 3 steps" % id)
	# every drivable car type gets sensible numbers, tuned is never worse than stock
	for vtype in Defs.VEHICLES:
		var s0 := stats(tuned_def(String(vtype), {}, {}))
		var s1 := stats(tuned_def(String(vtype), {"engine": 2, "tires": 2}, {"turbo": 3, "gearbox": 3, "weight": 3}))
		for k in s0:
			if float(s1[k]) < float(s0[k]) - 0.0001 or float(s0[k]) <= 0.0 or float(s1[k]) > 1.0:
				bad.append("%s: bar %s is wrong (%s -> %s)" % [vtype, k, s0[k], s1[k]])
		if float(s1.power) <= float(s0.power) or float(s1.speed) <= float(s0.speed):
			bad.append("%s: tuning does not make it faster" % vtype)
	# a save file full of rubbish must come out clean
	var keep := cars
	apply_state({"cars": {"Good": [2.0, 99, -4, 7, "x", []], "": [1], "Junk": "text", "Zero": [0, 0], 5: [1],
		"Str": ["3"], "Dict": {"turbo": 3}}})
	if cars.size() != 1 or not cars.has("Good"):
		bad.append("apply_state kept rubbish: %s" % str(cars))
	elif int(cars.Good.get("turbo", 0)) != 2 or int(cars.Good.get("gearbox", 0)) != 3 or cars.Good.has("weight") or int(cars.Good.get("brakes", 0)) != 3 or cars.Good.size() != 3:
		bad.append("apply_state did not clamp: %s" % str(cars.Good))
	elif typeof(cars.Good.turbo) != TYPE_INT:
		bad.append("apply_state kept a float")
	var round_trip := state()
	var before := cars.duplicate(true)
	apply_state(JSON.parse_string(JSON.stringify(round_trip)))
	if cars != before:
		bad.append("state does not survive a save and load: %s -> %s" % [str(before), str(cars)])
	apply_state({"cars": 12})
	if not cars.is_empty():
		bad.append("apply_state accepted a number as the car list")
	var many := {}
	for i in 200:
		many["A vehicle with a long name %d" % i] = [3, 3, 3]
	apply_state({"cars": many})
	if cars.size() > MAX_CARS or JSON.stringify(state()).length() > 2000:
		bad.append("state can grow too big (%d cars, %d bytes)" % [cars.size(), JSON.stringify(state()).length()])
	apply_state({})
	if not cars.is_empty():
		bad.append("apply_state({}) did not reset")
	for id in STATE_ORDER:
		if not PARTS.has(id):
			bad.append("saved part %s is not in the price list" % id)
	for id in PART_ORDER:
		if not STATE_ORDER.has(id):
			bad.append("part %s would not be saved" % id)
	cars = keep
	if perf_sig("no such car") != "":
		bad.append("perf_sig of an unknown car is not empty")
	return bad


## Screenshot helper: `--shot ext_tuning` (garage by day), ext_tuning_night, ext_tuning_screen,
## ext_tuning_test (the checks; works headless).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await TuningShots.run(mode, main, player)
