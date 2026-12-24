class_name PoiRules
extends RefCounted
## Host-side rules for the new places (scripts/poi). Everything works on the shared "poi" dictionary
## (Game.missions.poi: synced to all players, sent to late joiners, written to the save), and the
## rule functions are pure so the unit tests can call them without a running world.

const LAP_MIN := 12.0    # no vehicle can physically lap Frostbite Raceway faster than this (411 m of bends)
const LAP_MAX := 600.0
const MAX_NAMES := 40    # the save never grows past this many racers

static var _last_lap_ms: Dictionary = {}  # peer -> ticks of the last accepted lap (host only)


# ------------------------------------------------------------------ Frostbite Raceway
## The raceway part of the state, with every field present and of the right type (old or
## hand-edited saves may miss some).
static func race(poi: Dictionary) -> Dictionary:
	if not (poi.get("race") is Dictionary):
		poi["race"] = {}
	var r: Dictionary = poi["race"]
	if not (r.get("best") is Dictionary):
		r["best"] = {}
	if not _is_num(r.get("record")):
		r["record"] = 0.0
	if not (r.get("record_by") is String):
		r["record_by"] = ""
	if not (r.get("record_car") is String):
		r["record_car"] = ""
	if not (r.get("last") is Array):
		r["last"] = []
	if not _is_num(r.get("laps")):
		r["laps"] = 0
	return r


static func _is_num(v: Variant) -> bool:
	return typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT


static func lap_valid(t: Variant) -> bool:
	return typeof(t) == TYPE_FLOAT and is_finite(t) and t >= LAP_MIN and t <= LAP_MAX


## Time stored in one "best" entry ([time, car]); 0 when the entry is missing or broken.
static func entry_time(e: Variant) -> float:
	if e is Array and (e as Array).size() > 0 and _is_num(e[0]):
		return float(e[0])
	if _is_num(e):
		return float(e)
	return 0.0


static func entry_car(e: Variant) -> String:
	if e is Array and (e as Array).size() > 1 and e[1] is String:
		return e[1]
	return ""


## Record one finished lap. Returns {ok, pb, record, time}: `pb` = that racer's new personal best,
## `record` = new track record.
static func submit_lap(poi: Dictionary, who: String, t: Variant, car: String) -> Dictionary:
	var out := {"ok": false, "pb": false, "record": false, "time": 0.0}
	if who == "" or not lap_valid(t):
		return out
	var lap := snappedf(float(t), 0.01)
	var r := race(poi)
	var best: Dictionary = r.best
	out.ok = true
	out.time = lap
	r.laps = int(r.laps) + 1
	r.last = [who, lap, car]
	var old := entry_time(best.get(who))
	if old <= 0.0 or lap < old:
		best[who] = [lap, car]
		out.pb = true
		_trim(best)
	if float(r.record) <= 0.0 or lap < float(r.record):
		r.record = lap
		r.record_by = who
		r.record_car = car
		out.record = true
	return out


## Keep only the MAX_NAMES fastest racers.
static func _trim(best: Dictionary) -> void:
	while best.size() > MAX_NAMES:
		var slow := ""
		var slow_t := -1.0
		for k in best:
			var bt := entry_time(best[k])
			if bt > slow_t:
				slow_t = bt
				slow = str(k)
		best.erase(slow)


## The fastest `n` racers as [name, time, car], quickest first (ties: by name, so every peer agrees).
static func top(poi: Dictionary, n: int) -> Array:
	var rows: Array = []
	var best: Dictionary = race(poi).best
	for k in best:
		var bt := entry_time(best[k])
		if bt > 0.0:
			rows.append([str(k), bt, entry_car(best[k])])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		if float(a[1]) != float(b[1]):
			return float(a[1]) < float(b[1])
		return str(a[0]) < str(b[0]))
	return rows.slice(0, maxi(n, 0))


static func best_of(poi: Dictionary, who: String) -> float:
	return entry_time(race(poi).best.get(who))


## 83.456 -> "1:23.46"
static func fmt(t: float) -> String:
	var s := snappedf(maxf(t, 0.0), 0.01)
	var mins := int(s / 60.0)
	return "%d:%05.2f" % [mins, s - mins * 60.0]


static func car_name(car: String) -> String:
	if Defs.VEHICLES.has(car):
		return str(Defs.VEHICLES[car].get("name", car))
	return ""


# ------------------------------------------------------------------ Snowcrown Castle: light the beacon
const BEACON_REWARD := 40000   # cents for the crew, once per in-game day
const BEACON_REACH := 7.0      # metres: you must stand at the brazier
const BEACON_BURN := 720.0     # in-game minutes the fire burns


## The castle part of the shared state, repaired so an old or broken save cannot crash anything.
static func castle(poi: Dictionary) -> Dictionary:
	if not (poi.get("castle") is Dictionary):
		poi["castle"] = {}
	var d: Dictionary = poi["castle"]
	if not _is_num(d.get("until")):
		d["until"] = 0.0
	if not _is_num(d.get("day")):
		d["day"] = 0
	if not _is_num(d.get("wins")):
		d["wins"] = 0
	if typeof(d.get("by")) != TYPE_STRING:
		d["by"] = ""
	return d


## `now` = in-game time in minutes since the world began (day * 1440 + minutes).
static func beacon_burning(poi: Dictionary, now: float) -> bool:
	return float(castle(poi).until) > now


## Somebody lights the beacon. Pays once per in-game day; a burning beacon cannot be lit again.
static func light_beacon(poi: Dictionary, who: String, now: float, day: int) -> Dictionary:
	var c := castle(poi)
	if float(c.until) > now:
		return {"ok": false, "paid": false, "why": "The beacon is already burning."}
	c["until"] = now + BEACON_BURN
	c["by"] = who.substr(0, 24)
	var paid := int(c.day) != day
	if paid:
		c["day"] = day
		c["wins"] = int(c.wins) + 1
	return {"ok": true, "paid": paid, "why": ""}


# ------------------------------------------------------------------ requests (host)
## Game.request("poi", [what, ...]) lands here on the host. `game` is the Game autoload.
static func handle(game: Node, peer: int, args: Array) -> void:
	if args.is_empty() or typeof(args[0]) != TYPE_STRING:
		return
	if not (game.missions.get("poi") is Dictionary):
		game.missions["poi"] = {}
	var poi: Dictionary = game.missions["poi"]
	match String(args[0]):
		"lap":
			if args.size() < 2 or not lap_valid(args[1]):
				return
			var car := driven_type(game, peer)
			if car == "":
				return  # only somebody at the wheel can set a lap
			var now := Time.get_ticks_msec()
			if _last_lap_ms.has(peer) and now - int(_last_lap_ms[peer]) < int(LAP_MIN * 900.0):
				return  # two laps cannot finish closer together than the shortest possible lap
			_last_lap_ms[peer] = now
			var who: String = Net.player_name(peer)
			var res := submit_lap(poi, who, args[1], car)
			if not res.ok:
				return
			var cn := car_name(car)
			var with := (" in the %s" % cn) if cn != "" else ""
			if res.record:
				game._announce("NEW LAP RECORD at Frostbite Raceway! %s - %s%s" % [who, fmt(res.time), with])
			elif res.pb:
				game._announce("%s set a personal best at Frostbite Raceway: %s%s" % [who, fmt(res.time), with])
			game._mark("missions")
		"beacon":
			var pn: Node3D = game._player_node(peer)
			if pn == null or MapPlan.to_today("castle", pn.global_position).distance_to(PoiCastle.BEACON_POS) > BEACON_REACH:   # --- rh2 seat --- the castle's own numbers
				return  # only somebody standing at the brazier can light it
			var lighter: String = Net.player_name(peer)
			var lit := light_beacon(poi, lighter, float(game.day) * 1440.0 + float(game.minutes), int(game.day))
			if not lit.ok:
				game._toast_to(peer, str(lit.why))
				return
			if lit.paid:
				game.wallet += BEACON_REWARD
				game._mark("econ")
				game._announce("%s lit the beacon of Snowcrown Castle - the crew earns %s" % [lighter, Defs.money(BEACON_REWARD)])
			else:
				game._announce("%s lit the beacon of Snowcrown Castle" % lighter)
			game._mark("missions")


## Vehicle type the peer is driving right now ("" when not at the wheel).
static func driven_type(game: Node, peer: int) -> String:
	for vname in game.seats:
		var arr: Variant = game.seats[vname]
		if arr is Array and (arr as Array).size() > 0 and int(arr[0]) == peer:
			for v in game.vehicles:
				if v is Dictionary and str(v.get("name", "")) == str(vname):
					return str(v.get("type", "")).substr(0, 32)
	return ""
