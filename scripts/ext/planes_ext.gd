class_name PlanesExt
extends RefCounted
## Feature seat "planes": aircraft you can fly, with friends on board.
## Files: scripts/ext/planes/ - plane.gd (the aircraft: a Vehicle that flies), plane_rules.gd (the sums and the
## written feel rules), plane_cam.gd (chase and cockpit camera), plane_hud.gd (slim read-out, hints, key card),
## plane_sound.gd (engine, wind, wheels, stall buzz made by code), plane_ctl.gd (the one node in the world),
## airfield_kit.gd (runway piece, windsock, hangar shell, parking marker for the map builders),
## plane_check.gd (flight check: measured numbers), plane_shots.gd (picture tour and two-PC runs).
## An aircraft is a row in Defs.VEHICLES with a "plane" part, so seats, fuel, saving, buying and late join are
## the car code's. THE PILOT'S PC OWNS THE PLANE while it is flown (like a driven car); the host owns it parked.
## Messages (the host decides):
##   planes_seat [vehicle name, seat]   move to another free seat of the vehicle you sit in
##   planes_course [milliseconds]       a pilot finished the hoops course (plane_course.gd); the host keeps the best
##   planes_buy [type]                  buy an aircraft at the Northwind flight desk (it stands on a free apron stand)
##   planes_hire [type]                 hire the airfield's own aircraft of that type until the end of the day
##   planes_repair                      repair the Barn Swallow in hangar 3 (5 plane parts + 12 planks there, $2,500)
##   planes_landed [strip id]           the pilot's PC: this aircraft just touched down on a strip (story "landed")
##   planes_lesson                      the pilot's PC: the lesson's five rings flown and landed on the runway
##   planes_freight [order id]          take an air freight order at the board (plane_freight.gd)
## On the new map (Northwind.on()) the host keeps the airfield's own aircraft: three for hire on the apron and the
## Barn Swallow in hangar 3 (locked until repaired; then lent free). Story notes: plane_fixed, lesson_done, landed.

## false = the game behaves exactly as if this feature did not exist (aircraft rows are then plain cars: do not
## leave any in a save).
const ON := true

const STATE_V := 2
const FLEET := [["skylark", "#f6ecda", 25000], ["meadowlark", "#3d6fb6", 40000], ["firefly", "#d9962b", 60000]]   # type, paint, hire per day (cents)
const SWALLOW_COLOR := "#b5452f"
const REPAIR_PARTS := 5
const REPAIR_PLANKS := 12
const REPAIR_COST := 250000
const CEILING := 420.0      # world height (m) where the air gets too thin to climb
const EDGE_BAND := 120.0    # metres over which the rim wind grows from nothing to a full turn-back
const EDGE_INSIDE := 30.0   # the turn-back starts this far inside the edge of the map
static var edge_off := false   # test only (flight check strip reaches past the map)
static var best: Dictionary = {}   # hoops course record: {"name": String, "ms": int}; empty = none yet
static var fleet: Dictionary = {}  # vehicle name -> "hire:<type>" or "swallow" (the airfield's own aircraft)
static var hired: Dictionary = {}  # vehicle name -> the day it is hired for
static var fixed := false          # the Barn Swallow is repaired
static var lesson := false         # someone flew the lesson
static var _landed_t: Dictionary = {}   # host: peer -> msec of the last "landed" note (one per 8 s)


static func edge_half() -> float:
	return MapBuilder.HALF - EDGE_INSIDE


## The ground the rim wind leaves alone: today's square map, or the new map's region (MapPlan.bounds()).
static func edge_rect() -> Rect2:
	if MapPlan.on():
		return MapPlan.bounds().grow(-EDGE_INSIDE)
	var h := edge_half()
	return Rect2(-h, -h, h * 2.0, h * 2.0)


static func is_plane(type: String) -> bool:
	return ON and Defs.VEHICLES.has(type) and (Defs.VEHICLES[type] as Dictionary).has("plane")


static func types() -> Array:
	var out: Array = []
	for t: String in Defs.VEHICLES:
		if (Defs.VEHICLES[t] as Dictionary).has("plane") and not (Defs.VEHICLES[t] as Dictionary).has("same_as"):
			out.append(t)   # a row "same_as" another (the Barn Swallow is a Skylark in barn red) is not listed twice
	return out


## The node for a vehicle row (scenes/world/world.gd asks here).
static func make_vehicle(type: String) -> Vehicle:
	if is_plane(type):
		return Aircraft.new()
	return Vehicle.new()


static func flat_rects() -> Array:
	return []


static func roads() -> Array:
	return []


static func places() -> Array:
	return []


static func height_offset(_x: float, _z: float) -> float:
	return 0.0


## Called once per world, after the base map. root is the World node.
static func build(root: Node3D) -> void:
	if root.get_node_or_null("PlaneCtl") == null:
		var c := PlaneCtl.new()
		c.name = "PlaneCtl"
		root.add_child(c)
	PlaneFreight.register()
	if Northwind.on() and not Settings.cl_yard:
		Northwind.build(root)
		PlaneCourse.make_lesson(root, Northwind.lesson_rings())


## Host: the airfield's own aircraft exist (new game, or an older save on the new map). Safe to call often.
static func ensure_fleet() -> void:
	if not Northwind.on() or Settings.cl_yard or Settings.cl_join != "" or (Net.is_online() and not Net.is_host()):
		return   # only the host (or a game alone) keeps the airfield's own aircraft; a joining PC gets them in the state
	var have := {}
	for v: Dictionary in Game.vehicles:
		if fleet.has(String(v.name)):
			have[fleet[String(v.name)]] = true
	var added := false
	for i in FLEET.size():
		var row: Array = FLEET[i]
		var key := "hire:" + String(row[0])
		if have.has(key) or not Defs.VEHICLES.has(String(row[0])):
			continue
		var s := Northwind.stand(i)
		var v := Game._add_vehicle(String(row[0]), String(row[1]), s.origin + Vector3(0, 0.5, 0), PI)
		fleet[String(v.name)] = key
		added = true
		if Net.is_online():
			Game._spawn_vehicle.rpc(v)
	if not have.has("swallow") and Defs.VEHICLES.has("swallow"):
		var sx := Northwind.swallow_xf()
		var v2 := Game._add_vehicle("swallow", SWALLOW_COLOR, sx.origin + Vector3(0, 0.3, 0), MapPlan.anchor("hangars").basis.get_euler().y)
		fleet[String(v2.name)] = "swallow"
		added = true
		if Net.is_online():
			Game._spawn_vehicle.rpc(v2)
	if added:
		Game.vehicles_changed.emit()
	PlaneFreight.refresh()
	Game.ext_sync("planes")


## Host: "" if peer may get into this vehicle, else the reason (shown to him). Cars: always "".
static func lock_reason(_peer: int, vname: String) -> String:
	if not ON or not fleet.has(vname):
		return ""
	var role := String(fleet[vname])
	if role == "swallow":
		return "" if fixed else "The Barn Swallow needs repair first: bring %d plane parts and %d planks to hangar 3 (and %s)." % [REPAIR_PARTS, REPAIR_PLANKS, Defs.money(REPAIR_COST)]
	if int(hired.get(vname, -1)) == Game.day:
		return ""
	var t := role.trim_prefix("hire:")
	return "This %s belongs to the airfield: hire it at the flight desk in the office." % String(Defs.VEHICLES.get(t, {}).get("name", "plane"))


## What hangar 3's repair corner says (any PC; counts what lies there).
static func swallow_prompt() -> String:
	if fixed:
		return "The Barn Swallow is ready to fly - Juno lends it free."
	var have := repair_have()
	return "Barn Swallow repair: plane parts %d/%d, planks %d/%d, %s.  E: Repair" % [mini(int(have[0]), REPAIR_PARTS), REPAIR_PARTS, mini(int(have[1]), REPAIR_PLANKS), REPAIR_PLANKS, Defs.money(REPAIR_COST)]


## What the repair can use: [plane parts, planks] - set down in hangar 3, or in the ranch storage (the plane parts
## found in Hollowbrook go there). Any PC.
static func repair_have() -> Array:
	var at := Northwind.hangar_xf(3) * Vector3(0, 0.5, 12.0)
	var parts := int(Game.inventory.get("plane_part", 0))
	var planks := int(Game.inventory.get("wood", 0))
	if ItemsExt.ON:
		parts += ItemsExt.count_near(at, "plane_part", 14.0) if ItemsDefs.known("plane_part") else 0
		planks += ItemsExt.count_near(at, "wood", 14.0)
	return [parts, planks]


## Host: takes n of a kind for the repair, first what lies in hangar 3, then from the ranch storage.
static func _repair_take(at: Vector3, kind: String, n: int) -> void:
	var got := 0
	if ItemsExt.ON and ItemsDefs.known(kind):
		got = ItemsExt.consume_near(at, kind, n, 14.0)
	if got < n:
		Game.inventory[kind] = maxi(0, int(Game.inventory.get(kind, 0)) - (n - got))


## The hire price of a type per day (cents); 0 if the airfield does not hire it out.
static func hire_price(type: String) -> int:
	for row: Array in FLEET:
		if String(row[0]) == type:
			return int(row[2])
	return 0


## The airfield's own aircraft of a type (vehicle name, "" if none).
static func fleet_plane(type: String) -> String:
	for vn: String in fleet:
		if String(fleet[vn]) == "hire:" + type:
			return vn
	return ""


static func _near_desk(peer: int) -> bool:
	var p := Game._player_node(peer)
	return p != null and p.global_position.distance_to(MapPlan.anchor("terminal").origin) < 45.0


## Host only. A rider changes seat inside the vehicle he sits in (cars too: nothing here is plane-only).
static func handle(peer: int, action: String, args: Array) -> bool:
	match action:
		"planes_seat":
			if args.size() < 2 or not (args[0] is String) or typeof(args[1]) != TYPE_INT:
				return true
			var vname: String = args[0]
			var want: int = args[1]
			if not Game.seats.has(vname):
				return true
			var arr: Array = Game.seats[vname]
			var cur := arr.find(peer)
			if cur < 0 or want < 0 or want >= arr.size() or want == cur or int(arr[want]) != 0:
				return true
			if cur == 0 or want == 0:
				# the pilot's seat changes hands only while it stands: nobody grabs or drops the controls in the air
				var v := Game._vehicle_node(vname)
				if v is Aircraft and not (v as Aircraft).can_leave():
					Game._toast_to(peer, "Land first, then swap seats.")
					return true
			arr[cur] = 0
			arr[want] = peer
			Game._broadcast_seats(vname)
			return true
		"planes_course":
			if args.size() < 1 or typeof(args[0]) != TYPE_INT:
				return true
			var ms: int = args[0]
			var seat := Game.seat_of(peer)
			if ms < PlaneCourse.MIN_MS or ms > 3600000 or seat.size() < 2 or int(seat[1]) != 0:
				return true   # only the pilot of an aircraft can have flown it, and nobody flies it in a blink
			var flies := false
			for v in Game.vehicles:
				if String(v.name) == String(seat[0]) and is_plane(String(v.type)):
					flies = true
			if not flies:
				return true
			if int(best.get("ms", 0)) <= 0 or ms < int(best.ms):
				best = {"name": Net.player_name(peer).left(24), "ms": ms}
				Game._announce("%s flew the hoops course in %s - new best!" % [Net.player_name(peer), PlaneCourse.time_text(ms)])
				Game.ext_sync("planes")
				if PlaneCourse.inst:
					PlaneCourse.inst.refresh_board()
			return true
		"planes_buy", "planes_hire":
			var t := String(args[0]) if args.size() >= 1 and args[0] is String else ""
			if not is_plane(t) or t == "swallow" or not Northwind.on():
				return true
			if not _near_desk(peer):
				Game._toast_to(peer, "Planes are sold and hired at the flight desk of Northwind Airfield.")
				return true
			if not StoryExt.open("flying") and not Game.sandbox:
				Game._toast_to(peer, "Juno: \"Nobody hires a plane from me until the Barn Swallow flies again. Hangar 3 - have a look.\"")
				return true
			if action == "planes_hire":
				var vn := fleet_plane(t)
				var price := hire_price(t)
				if vn == "" or price <= 0:
					return true
				if int(hired.get(vn, -1)) == Game.day:
					Game._toast_to(peer, "It is already yours until tonight.")
					return true
				if Game.wallet < price and not Game.sandbox:
					Game._toast_to(peer, "Not enough money (%s needed)." % Defs.money(price))
					return true
				Game.wallet -= price
				hired[vn] = Game.day
				Game._mark("econ")
				Game.ext_sync("planes")
				Game._announce("%s hired the %s until tonight - it stands on the apron." % [Net.player_name(peer), String(Defs.VEHICLES[t].name)])
				return true
			var cost := int(Defs.VEHICLES[t].price)
			if Game.wallet < cost and not Game.sandbox:
				Game._toast_to(peer, "Not enough money (%s needed)." % Defs.money(cost))
				return true
			if Game.vehicles.size() >= 40:
				Game._toast_to(peer, "The apron is full.")
				return true
			var spot := _free_stand()
			Game.wallet -= cost
			var v := Game._add_vehicle(t, ["#f6ecda", "#3d6fb6", "#a8443a", "#2e8b57"][Game.vehicles.size() % 4], spot.origin + Vector3(0, 0.5, 0), PI)
			if Net.is_online():
				Game._spawn_vehicle.rpc(v)
			Game.vehicles_changed.emit()
			Game._add_xp(10)
			Game._mark("econ")
			Game._announce("%s bought a %s! It stands on the Northwind apron." % [Net.player_name(peer), String(Defs.VEHICLES[t].name)])
			return true
		"planes_repair":
			if fixed or not Northwind.on():
				return true
			var at := Northwind.hangar_xf(3) * Vector3(0, 0.5, 12.0)
			var p := Game._player_node(peer)
			if p == null or p.global_position.distance_to(at) > 20.0:
				return true
			var have := repair_have()
			var parts := int(have[0])
			var planks := int(have[1])
			if parts < REPAIR_PARTS or planks < REPAIR_PLANKS:
				Game._toast_to(peer, "Juno: \"I need %d plane parts and %d planks - here in hangar 3 or in your ranch storage.\" (%d/%d parts, %d/%d planks)" % [REPAIR_PARTS, REPAIR_PLANKS, parts, REPAIR_PARTS, planks, REPAIR_PLANKS])
				return true
			if Game.wallet < REPAIR_COST and not Game.sandbox:
				Game._toast_to(peer, "The repair costs %s." % Defs.money(REPAIR_COST))
				return true
			_repair_take(at, "plane_part", REPAIR_PARTS)
			_repair_take(at, "wood", REPAIR_PLANKS)
			Game.wallet -= REPAIR_COST
			fixed = true
			Game._mark("econ")
			Game.ext_sync("planes")
			Game._announce("The Barn Swallow is mended! Juno lends it free - she has a flying lesson ready.")
			StoryExt.note("plane_fixed", "", 1, peer)
			return true
		"planes_landed":
			var strip := String(args[0]) if args.size() >= 1 and args[0] is String else ""
			var seat2 := Game.seat_of(peer)
			if strip == "" or seat2.size() < 2 or int(seat2[1]) != 0:
				return true
			var pl := Game._vehicle_node(String(seat2[0]))
			if not (pl is Aircraft) or Northwind.strip_at(pl.global_position) != strip:
				return true
			var now := Time.get_ticks_msec()
			if now - int(_landed_t.get(peer, -99999)) < 8000:
				return true
			_landed_t[peer] = now
			StoryExt.note("landed", strip, 1, peer)
			PlaneFreight.landed(peer, String(seat2[0]), strip)
			return true
		"planes_freight":
			if args.size() < 1 or typeof(args[0]) != TYPE_INT or not Northwind.on():
				return true
			if not _near_desk(peer):
				return true
			PlaneFreight.take(peer, int(args[0]))
			return true
		"planes_lesson":
			var seat3 := Game.seat_of(peer)
			if seat3.size() < 2 or int(seat3[1]) != 0:
				return true
			var pl3 := Game._vehicle_node(String(seat3[0]))
			if not (pl3 is Aircraft) or Northwind.strip_at(pl3.global_position) != "air_strip":
				return true
			if not lesson:
				lesson = true
				Game.ext_sync("planes")
				Game._announce("%s flew Juno's lesson: five rings and a landing. Air freight is open!" % Net.player_name(peer))
			StoryExt.note("lesson_done", "", 1, peer)
			return true
	return false


## The first apron stand with no aircraft on it (the last one if all are taken).
static func _free_stand() -> Transform3D:
	for i in range(FLEET.size(), Northwind.STANDS):
		var s := Northwind.stand(i)
		var free := true
		for v: Dictionary in Game.vehicles:
			var node := Game._vehicle_node(String(v.name))
			var at: Vector3 = node.global_position if node else Vector3(float(v.x), float(v.y), float(v.z))
			if Vector2(at.x, at.z).distance_to(Vector2(s.origin.x, s.origin.z)) < 8.0:
				free = false
				break
		if free:
			return s
	return Northwind.stand(Northwind.STANDS - 1)


static func state() -> Dictionary:
	return {"v": STATE_V, "best": best, "fleet": fleet, "hired": hired, "fixed": fixed, "lesson": lesson, "freight": PlaneFreight.state(), "done": PlaneFreight.done}


static func apply_state(d: Dictionary) -> void:
	fleet = {}
	hired = {}
	var f: Variant = d.get("fleet")
	if f is Dictionary:
		for k: Variant in f:
			var role: Variant = (f as Dictionary)[k]
			if k is String and role is String and (String(role) == "swallow" or String(role).begins_with("hire:")):
				fleet[String(k).left(16)] = String(role).left(24)
	var h: Variant = d.get("hired")
	if h is Dictionary:
		for k2: Variant in h:
			var dv: Variant = (h as Dictionary)[k2]
			if k2 is String and (dv is int or dv is float):
				hired[String(k2).left(16)] = int(dv)
	PlaneFreight.apply(d.get("freight"), d.get("done"))
	fixed = bool(d.get("fixed", false)) if (d.get("fixed") is bool) else false
	lesson = bool(d.get("lesson", false)) if (d.get("lesson") is bool) else false
	var b: Variant = d.get("best")
	best = {}
	if b is Dictionary and (b as Dictionary).get("name") is String and ((b as Dictionary).get("ms") is int or (b as Dictionary).get("ms") is float):
		var ms := int((b as Dictionary).ms)
		if ms >= PlaneCourse.MIN_MS and ms <= 3600000:
			best = {"name": String((b as Dictionary).name).left(24), "ms": ms}
	if PlaneCourse.inst:
		PlaneCourse.inst.refresh_board()


static func shot(mode: String, main: Node, player: Node3D) -> void:
	await PlaneShots.run(mode, main, player)
