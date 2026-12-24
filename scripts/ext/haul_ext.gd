class_name HaulExt
extends RefCounted
## Feature seat "haul": Grandpa's pickup, slots per vehicle, trailers and the hitch, the dealership lot,
## the wheelbarrow (docs/full/GAME_DESIGN.md, section 12). Files: scripts/ext/haul/.
##   - Trailers are rows of Game.vehicles of type "trailer_*" (saved, sent to late joiners and drawn like cars)
##     whose node is a HaulTrailer (scripts/ext/haul/haul_trailer.gd): no engine, no free physics, hangs on a
##     car's tow ball and follows it like a wagon on a rail.
##   - Which trailer hangs on which car, the ramps, the market's rental trailer and Grandpa's pickup are this
##     seat's state (below), decided by the host and sent whole when it changes (it is small).
## Requests (host decides; the player must be there):
##   haul_hitch [car, trailer]   driver's seat, the tow ball within 2.5 m of the coupler (a market trailer is
##                               rented on the spot)
##   haul_unhitch [trailer]      on foot at the coupler, the car standing
##   haul_ramp [trailer]         on foot at the trailer's tail: ramp down / up
##   haul_ramp_up [trailer]      the driver's PC when the car sets off with the ramp down: it folds up
##   haul_rent [trailer]         on foot at the market's trailer: $25 a day until it is parked back there
##   haul_phi [trailer, angle]   the driver's PC, once the car stands: the trailer's angle, so every copy agrees
##   haul_buy [type]             at Sleighway Motors: the car or trailer is the ranch's, standing in the lot's aisle
##   haul_test [type]            at Sleighway Motors: a free 3-minute test drive (the player is put in the seat)
##   haul_test_end []            the test driver's PC: time is up or he went too far - the car goes back
##   haul_sell [vehicle]         on the "We buy" pad: 60% of the price plus half of the upgrades
##   haul_restore [vehicle]      at Wrench & Wreath, in Grandpa's pickup: $400, full power, 8 slots
##   haul_push [barrow]          E at a wheelbarrow's handles: push it / let it go

## false = the game behaves exactly as if this feature did not exist.
const ON := true
const STATE_V := 1
const MARKET := "market"
const RETURN_R := 18.0        # unhitched this close to the market's trailer spot = given back

static var hitch: Dictionary = {}    # trailer name -> car name
static var phis: Dictionary = {}     # trailer name -> its angle to the car when the driver last stopped
static var ramps: Dictionary = {}    # trailer name -> true while its ramp is down
static var lot: Dictionary = {}      # trailer name -> "market" (the market's own, rented out by the day)
static var rent: Dictionary = {}     # trailer name -> game day it was rented
static var park: Dictionary = {}     # trailer name -> [x, y, z, yaw, pitch, roll] where it was unhitched
static var old := ""                 # Grandpa's pickup (vehicle name)
static var restored := false
static var tests: Dictionary = {}    # test car name -> [driver peer, seconds it lasts]
static var push: Dictionary = {}     # wheelbarrow name -> the peer pushing it
static var barrow_given := false     # Grandpa's wheelbarrow was put by the shed (once per ranch)
static var gone: Array = []          # vehicle names taken away (sold, test drive over): every PC drops them
static var _loaded_noted: Dictionary = {}   # animal id -> true (story "trailer_loaded" sent)
static var _test_t: Dictionary = {}  # host: test car name -> msec it started
static var _armed: Dictionary = {}   # this PC: trailer -> its parked pose once the driver had driven off from it
const TEST_SECONDS := 180
const TEST_RANGE := 600.0


# ------------------------------------------------------------------ what other seats call

## Will: say how many slots a vehicle has for items (its own bed, by vehicle name such as "V100"; a hitched
## trailer is asked separately by its own name). Built by: haul. Any PC. Callers may assume: 0 or more;
## 0 for an unknown vehicle. A stock trailer with animals in it takes no goods.
static func slots(vehicle: String) -> int:
	var row := _row(vehicle)
	if row.is_empty():
		return 0
	var type := String(row.get("type", ""))
	if type == HaulDefs.BARROW:
		return HaulDefs.BARROW_SLOTS
	if HaulDefs.is_trailer(type):
		if _animals_in(vehicle) > 0:
			return 0
		return int((Defs.FULL_TRAILERS[type] as Dictionary).get("slots", 0))
	var bonus := 0
	if row.get("up") is Dictionary:
		bonus = int(Defs.UPGRADE_CARGO[clampi(int((row.up as Dictionary).get("cargo", 0)), 0, 2)])
	if vehicle == old and old != "":
		return (HaulDefs.RESTORED_SLOTS if restored else HaulDefs.OLD_SLOTS) + bonus
	if Defs.FULL_SLOTS.has(type):
		return int(Defs.FULL_SLOTS[type]) + bonus
	return maxi(0, Game._cargo_cap(vehicle))


## Will: name the trailer hitched to a vehicle. Built by: haul. Any PC. Callers may assume: the trailer's
## vehicle name, or "" when nothing is hitched.
static func trailer_of(vehicle: String) -> String:
	for t: String in hitch:
		if String(hitch[t]) == vehicle:
			return t
	return ""


## The car a trailer hangs on, or "". Any PC.
static func car_of(trailer: String) -> String:
	return String(hitch.get(trailer, ""))


## Is this vehicle (by name) a trailer? Any PC.
static func is_trailer(vehicle: String) -> bool:
	return HaulDefs.is_trailer(type_of(vehicle))


static func type_of(vehicle: String) -> String:
	return String(_row(vehicle).get("type", ""))


## What players call this vehicle: "Grandpa's Ranchhand", "Bramble Stockman Trailer", "Comet Family Sedan". Any PC.
static func name_of(vehicle: String) -> String:
	if vehicle != "" and vehicle == old:
		return "Grandpa's Ranchhand"
	var type := type_of(vehicle)
	if HaulDefs.is_trailer(type):
		return String((Defs.FULL_TRAILERS[type] as Dictionary).name)
	return String(Defs.VEHICLES.get(type, {}).get("name", "vehicle"))


## Is this Grandpa's old pickup (it can never be sold)? Any PC.
static func is_grandpas(vehicle: String) -> bool:
	return vehicle != "" and vehicle == old


## Where a trailer node stands when it is made: its parked pose when it was unhitched right there, else the row's.
static func park_pose(vname: String, xform: Transform3D) -> Transform3D:
	var p: Variant = park.get(vname)
	if p is Array and (p as Array).size() == 6:
		var a: Array = p
		var o := Vector3(float(a[0]), float(a[1]), float(a[2]))
		if Vector2(o.x - xform.origin.x, o.z - xform.origin.z).length() < 0.6:
			return _pose_xf(a)
	return Transform3D(Basis(Vector3.UP, xform.basis.get_euler().y), xform.origin)


static func _pose_xf(a: Array) -> Transform3D:
	var b := Basis.from_euler(Vector3(float(a[4]), float(a[3]), float(a[5])), EULER_ORDER_YXZ)
	return Transform3D(b, Vector3(float(a[0]), float(a[1]), float(a[2])))


static func _row(vehicle: String) -> Dictionary:
	for v: Dictionary in Game.vehicles:
		if String(v.get("name", "")) == vehicle:
			return v
	return {}


static func _animals_in(vehicle: String) -> int:
	var key := "veh:%s" % vehicle
	var n := 0
	for a: Dictionary in Game.animals:
		if String(a.get("at", "")) == key:
			n += 1
	return n


static func _world() -> Node3D:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.get_first_node_in_group("world") as Node3D if tree else null


static func _node(vname: String) -> Vehicle:
	var w := _world()
	if w == null or vname == "" or not w.has_method("get_vehicle"):
		return null
	return w.get_vehicle(vname) as Vehicle


# ------------------------------------------------------------------ the plug-in board's hooks (scripts/ext/ext.gd)

static func flat_rects() -> Array:
	return []


static func roads() -> Array:
	return []


static func places() -> Array:
	return []


static func height_offset(_x: float, _z: float) -> float:
	return 0.0


static func build(root: Node3D) -> void:
	if root.get_node_or_null("HaulHub") == null:
		var h := HaulHub.new()
		h.name = "HaulHub"
		root.add_child(h)
	HaulDealer.lot_on = false
	var w := HaulDealer.where()
	if bool(w[1]) and root.get_node_or_null("HaulDealer") == null:
		root.add_child(HaulDealer.make(w[0]))


## Host only. Request names start with "haul_". true = handled.
static func handle(peer: int, action: String, args: Array) -> bool:
	match action:
		"haul_hitch":
			_hitch(peer, Game._str_arg(args, 0), Game._str_arg(args, 1))
		"haul_unhitch":
			_unhitch(peer, Game._str_arg(args, 0))
		"haul_ramp":
			_ramp(peer, Game._str_arg(args, 0))
		"haul_ramp_up":
			var rt := Game._str_arg(args, 0)
			if hitch.has(rt) and ramps.has(rt) and Game.driver_of(String(hitch[rt])) == peer:
				ramps.erase(rt)
				_changed()
		"haul_rent":
			_rent(peer, Game._str_arg(args, 0))
		"haul_phi":
			_phi(peer, Game._str_arg(args, 0), Game._float_arg(args, 1, -1.2, 1.2))
		"haul_buy":
			_buy(peer, Game._str_arg(args, 0))
		"haul_test":
			_test(peer, Game._str_arg(args, 0))
		"haul_test_end":
			for vn: String in tests.keys():
				if int((tests[vn] as Array)[0]) == peer:
					end_test(vn)
		"haul_sell":
			_sell(peer, Game._str_arg(args, 0))
		"haul_restore":
			_restore(peer, Game._str_arg(args, 0))
		"haul_push":
			_push(peer, Game._str_arg(args, 0))
		_:
			return false
	return true


## Saved and sent to late joiners. {} = nothing yet.
static func state() -> Dictionary:
	return {"v": STATE_V, "hitch": hitch.duplicate(), "phi": phis.duplicate(), "ramp": ramps.duplicate(), "lot": lot.duplicate(),
		"rent": rent.duplicate(), "park": park.duplicate(true), "old": old, "restored": restored, "tests": tests.duplicate(true), "gone": gone.duplicate(),
		"push": push.duplicate(), "barrow": barrow_given}


## Take a state from a save file or from the host. {} means a brand-new game: reset to defaults.
static func apply_state(d: Dictionary) -> void:
	hitch = _clean_map(d.get("hitch"), TYPE_STRING)
	phis = {}
	var ph: Variant = d.get("phi")
	if ph is Dictionary:
		for k: Variant in ph:
			var f: Variant = (ph as Dictionary)[k]
			if k is String and (f is float or f is int) and is_finite(float(f)):
				phis[k] = clampf(float(f), -HaulDefs.TOW_MAX_ANGLE, HaulDefs.TOW_MAX_ANGLE)
	ramps = _clean_map(d.get("ramp"), TYPE_BOOL)
	lot = _clean_map(d.get("lot"), TYPE_STRING)
	rent = {}
	var rn: Variant = d.get("rent")
	if rn is Dictionary:
		for k: Variant in rn:
			if k is String and ((rn as Dictionary)[k] is int or (rn as Dictionary)[k] is float):
				rent[k] = int((rn as Dictionary)[k])
	park = {}
	var pk: Variant = d.get("park")
	if pk is Dictionary:
		for k: Variant in pk:
			var a: Variant = (pk as Dictionary)[k]
			if k is String and a is Array and (a as Array).size() == 6:
				var ok := true
				for x: Variant in a:
					ok = ok and (x is float or x is int) and is_finite(float(x))
				if ok:
					park[k] = (a as Array).duplicate()
	old = String(d.get("old", "")) if d.get("old") is String else ""
	restored = bool(d.get("restored", false)) if d.get("restored") is bool else false
	tests = {}
	var ts: Variant = d.get("tests")
	if ts is Dictionary:
		for k: Variant in ts:
			var a: Variant = (ts as Dictionary)[k]
			if k is String and a is Array and (a as Array).size() == 2 and (a as Array)[0] is int and ((a as Array)[1] is int or (a as Array)[1] is float):
				tests[k] = [int(a[0]), int(a[1])]
	push = _clean_map(d.get("push"), TYPE_INT)
	barrow_given = bool(d.get("barrow", false)) if d.get("barrow") is bool else false
	gone = []
	var gn: Variant = d.get("gone")
	if gn is Array:
		for x: Variant in gn:
			if x is String and gone.size() < 40:
				gone.append(x)
	_drop_gone()
	if d.is_empty():
		_loaded_noted = {}
		_parked_checked = false
	var tree := Engine.get_main_loop() as SceneTree
	var hub: HaulHub = tree.root.find_child("HaulHub", true, false) as HaulHub if tree and tree.root else null
	if hub:
		hub.refresh_soon()


static func _clean_map(v: Variant, want: int) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k: Variant in v:
			if k is String and typeof((v as Dictionary)[k]) == want and String(k).length() <= 32:
				out[k] = (v as Dictionary)[k]
	return out


# ------------------------------------------------------------------ every PC: nodes follow the state
static func refresh_nodes() -> void:
	var w := _world()
	if w == null or not w.has_method("get_vehicle"):
		return
	for v: Dictionary in Game.vehicles:
		var vname := String(v.get("name", ""))
		var node := w.get_vehicle(vname) as Vehicle
		if node == null:
			continue
		if node is HaulBarrow:
			var by := int(push.get(vname, 0))
			if by == 0 and (node as HaulBarrow).pusher != null and park.has(vname):
				node.global_transform = _pose_xf(park[vname])
			(node as HaulBarrow).push_by(Game._player_node(by) if by != 0 else null)
		elif node is HaulTrailer:
			var t := node as HaulTrailer
			var car: Vehicle = w.get_vehicle(String(hitch.get(vname, ""))) as Vehicle if hitch.has(vname) else null
			if car == null and t.tow != null and park.has(vname):
				t.global_transform = _pose_xf(park[vname])
			t.hang_on(car, float(phis.get(vname, NAN)))
			t.set_ramp(ramps.has(vname), not t.has_meta("haul_seen"))
			t.set_meta("haul_seen", true)
		else:
			tune(node)
			_dress_old(node)
			if tests.has(vname) and node.get_node_or_null("HaulTestPlate") == null:
				var plate := Label3D.new()
				plate.name = "HaulTestPlate"
				plate.text = "TEST"
				plate.font_size = 64
				plate.pixel_size = 0.004
				plate.modulate = Color("#3b2a20")
				plate.outline_size = 14
				plate.outline_modulate = Color("#f6ecda")
				plate.position = Vector3(0.0, 0.75, node.half_length() + 0.03)
				node.add_child(plate)


## A car's handling numbers with this seat's part in them: Grandpa's tired engine (80 %) and 15 % less top
## speed while it pulls a trailer. With neither, the car's own numbers are put back untouched (the same row).
## Also called at the end of Vehicle.apply_upgrades.
static func tune(car: Vehicle) -> void:
	if car == null or car is HaulTrailer:
		return
	if not car.has_meta("haul_base") or not car.has_meta("haul_set") or not is_same(car.get_meta("haul_set"), car.def):
		car.set_meta("haul_base", car.def)
	var base: Dictionary = car.get_meta("haul_base")
	var eng := HaulDefs.OLD_ENGINE if is_grandpas(String(car.name)) and not restored else 1.0
	var spd := HaulDefs.TOW_SPEED if trailer_of(String(car.name)) != "" else 1.0
	if eng == 1.0 and spd == 1.0:
		car.def = base
	else:
		var d := base.duplicate(true)
		d["engine"] = float(d.get("engine", 0.0)) * eng
		d["top_speed"] = float(d.get("top_speed", 0.0)) * spd
		car.def = d
	car.set_meta("haul_set", car.def)


## Grandpa's pickup wears the art seat's rust patches until the garage restores it.
static func _dress_old(car: Vehicle) -> void:
	var want := is_grandpas(String(car.name)) and not restored
	var have: Node = car.model.get_node_or_null("HaulRust") if car.model else null
	if want and have == null and car.model:
		var rust := Toon.model(HaulDefs.ART % "pickup_rust_overlay")
		if rust:
			rust.name = "HaulRust"
			car.model.add_child(rust)
			Toon.apply(rust, 0.0)
	elif not want and have != null:
		have.queue_free()
	if is_grandpas(String(car.name)) and car.get_node_or_null("HaulPlate") == null:
		var plate := Label3D.new()
		plate.name = "HaulPlate"
		plate.text = "B. THISTLE"
		plate.font_size = 22
		plate.pixel_size = 0.002
		plate.modulate = Color("#c9a23a")
		plate.outline_size = 4
		plate.outline_modulate = Color("#3b2a12")
		plate.position = Vector3(0.0, 0.62, car.half_length() + 0.02)
		car.add_child(plate)


# ------------------------------------------------------------------ host: keeping things in order
static func _changed() -> void:
	Game.ext_sync("haul")
	refresh_nodes()


## Host, when vehicles changed or a game was loaded: Grandpa's pickup is known, the market has its trailer,
## nothing hangs on a car that is gone.
static func host_check() -> void:
	if not Game.active:
		return
	var changed := false
	if old == "" or _row(old).is_empty():
		for v: Dictionary in Game.vehicles:
			if String(v.get("type", "")) == "bramble":
				old = String(v.name)
				restored = false
				v["color"] = HaulDefs.OLD_PAINT
				v["fuel"] = HaulDefs.OLD_FUEL
				var car := _node(old)
				if car:
					car.set_paint(Color(HaulDefs.OLD_PAINT))
					car.fuel = HaulDefs.OLD_FUEL
				var w := _world()
				if w and w.has_method("set_vehicle_fuel"):
					w.set_vehicle_fuel(old, HaulDefs.OLD_FUEL)
				if Net.is_online():
					Game._sync_paint.rpc(old, HaulDefs.OLD_PAINT)
				changed = true
				break
	for t: String in hitch.keys():
		if _row(t).is_empty() or _row(String(hitch[t])).is_empty():
			hitch.erase(t)
			changed = true
	for dict: Dictionary in [phis, ramps, lot, rent, park]:
		for t: String in dict.keys():
			if _row(t).is_empty():
				dict.erase(t)
				changed = true
	for b: String in push.keys():
		if _row(b).is_empty() or not Net.players.has(int(push[b])) and Net.is_online():
			push.erase(b)
			changed = true
	if not barrow_given:
		barrow_given = true
		var sh := Spots.at("shed")
		# not beside a car: E at the pickup's door must always offer the pickup (the story says "Hop in the pickup")
		var bp := _free_near(sh + Vector3(2.5, 0, 2.5), 1.2, true, 6.0)
		var bv := Game._add_vehicle(HaulDefs.BARROW, "#5d7a8c", bp, 0.6)
		if Net.is_online():
			Game._spawn_vehicle.rpc(bv)
		Game.vehicles_changed.emit()
		changed = true
	if not lot.values().has(MARKET):
		var xf := market_spot()
		var v := Game._add_vehicle("trailer_stock", "#4f7a4a", xf.origin, xf.basis.get_euler().y)
		lot[String(v.name)] = MARKET
		if Net.is_online():
			Game._spawn_vehicle.rpc(v)
		Game.vehicles_changed.emit()
		changed = true
	if changed:
		_changed()


## Where the market keeps its rental trailer: beside the livestock market's loading ramp; in the test yard
## (no town) a free spot in the ranch yard stands in for it.
static func market_spot() -> Transform3D:
	if MapPlan.on() and not MapPlan.place("livestock").is_empty():
		# the new map: in the market's forecourt, to one side of the building, its hook towards the street
		var a := MapPlan.anchor("livestock")
		var l := MapPlan.lot(String(MapPlan.place("livestock").get("lot", "")))
		var bld: Dictionary = l.get("bld", {})
		var half_w := float(l.get("w", 60.0)) * 0.5
		var x := minf(half_w - 6.0, float(bld.get("w", 40.0)) * 0.5 + 4.0)
		var z := float(bld.get("d", 30.0)) * 0.5 + 8.0
		var o := a * Vector3(x, 0, z)
		o.y = MapPlan.height(o.x, o.z)
		return Transform3D(a.basis * Basis(Vector3.UP, PI), o)
	if Spots.has("market_ramp"):
		var m := Spots.at("market_ramp")
		var p := _free_near(m + Vector3(0, 0, 9), 4.0, false)
		return Transform3D(Basis(), p)
	var g := Spots.at("gate")
	var w := Spots.at("well")
	var p2 := _free_near(g.lerp(w, 0.35), 5.0, true)
	return Transform3D(Basis(Vector3.UP, atan2(-(w - g).x, -(w - g).z)), p2)


static func _free_near(c: Vector3, r: float, ranch: bool, keep_off: float = 0.0) -> Vector3:
	for ring in 16:
		var n := maxi(1, ring * 6)
		for i in n:
			var a := TAU * float(i) / float(n)
			var x := c.x + cos(a) * float(ring) * 2.0
			var z := c.z + sin(a) * float(ring) * 2.0
			if ranch and (RanchSpots.blocked(x, z, r) or not RanchSpots.is_land(x, z, r)):
				continue
			if keep_off > 0.0 and _near_a_vehicle(x, z, keep_off):
				continue
			return Vector3(x, MapBuilder.height(x, z), z)
	return Vector3(c.x, MapBuilder.height(c.x, c.z), c.z)


## Host, at the start of each day: a rented trailer that is still out costs another day.
static func charge_rent() -> void:
	var fee := int(Defs.FULL_TRAILER_RENT)
	var n := 0
	for t: String in rent:
		if Game.wallet >= fee:
			Game.wallet -= fee
			n += 1
	if n > 0:
		Game._mark("econ")
		Game._announce("Trailer rent for another day: %s" % Defs.money(fee * n))


# ------------------------------------------------------------------ host: requests
static func _peer_pos(peer: int) -> Vector3:
	var n := Game._player_node(peer)
	return n.global_position if n else Vector3.INF


static func _hitch(peer: int, car_name: String, tname: String) -> void:
	var car := _node(car_name)
	var tr := _node(tname) as HaulTrailer
	if car == null or tr == null or car is HaulTrailer or Game.driver_of(car_name) != peer:
		return
	if not HaulDefs.tows(String(car.vtype)) or hitch.has(tname) or trailer_of(car_name) != "":
		return
	var ball := car.global_transform * HaulDefs.ball(car)
	var cp := tr.coupler_world()
	if Vector2(ball.x - cp.x, ball.z - cp.z).length() > HaulDefs.HITCH_REACH + 1.0 or absf(ball.y - cp.y) > 1.5:
		Game._toast_to(peer, "Back up closer: the tow ball must be right at the trailer's hook.")
		return
	if lot.get(tname, "") == MARKET and not rent.has(tname):
		if not _rent_now(peer, tname):
			return
	hitch[tname] = car_name
	ramps.erase(tname)
	park.erase(tname)
	var cy := HaulTrailer._yaw_of(car.global_transform.basis)
	phis[tname] = clampf(angle_difference(cy, HaulTrailer._yaw_of(tr.global_transform.basis)), -HaulDefs.TOW_MAX_ANGLE, HaulDefs.TOW_MAX_ANGLE)
	StoryExt.note("hitched", "", 1, peer)
	Game._announce("%s hitched the %s to %s." % [Net.player_name(peer), name_of(tname), name_of(car_name)])
	_changed()


static func _unhitch(peer: int, tname: String) -> void:
	var tr := _node(tname) as HaulTrailer
	if tr == null or not hitch.has(tname):
		return
	var at := _peer_pos(peer)
	if at == Vector3.INF or at.distance_to(tr.coupler_world()) > 4.5:
		return
	var car := _node(String(hitch[tname]))
	if car and car.net_velocity().length() > 1.5:
		Game._toast_to(peer, "Stop the car first.")
		return
	var pose := tr.pose()
	hitch.erase(tname)
	phis.erase(tname)
	park[tname] = pose
	var row := _row(tname)
	row["x"] = float(pose[0])
	row["y"] = float(pose[1])
	row["z"] = float(pose[2])
	row["yaw"] = float(pose[3])
	var said := "%s unhitched the %s." % [Net.player_name(peer), name_of(tname)]
	if rent.has(tname) and Vector2(float(pose[0]), float(pose[2])).distance_to(_v2(market_spot().origin)) < RETURN_R:
		rent.erase(tname)
		said = "%s brought the %s back to the market. Thank you!" % [Net.player_name(peer), name_of(tname)]
	Game._announce(said)
	_changed()


static func _v2(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


static func _ramp(peer: int, tname: String) -> void:
	var tr := _node(tname) as HaulTrailer
	if tr == null:
		return
	var at := _peer_pos(peer)
	if at == Vector3.INF or at.distance_to(tr.global_position) > tr.interact_radius + 2.0:
		return
	if tr.tow != null and tr.tow.net_velocity().length() > 1.0:
		Game._toast_to(peer, "Not while it is moving.")
		return
	if ramps.has(tname):
		ramps.erase(tname)
	else:
		ramps[tname] = true
	_changed()


static func _rent(peer: int, tname: String) -> void:
	var tr := _node(tname)
	var at := _peer_pos(peer)
	if tr == null or at == Vector3.INF or at.distance_to(tr.global_position) > 9.0:
		return
	if lot.get(tname, "") != MARKET or rent.has(tname):
		return
	if _rent_now(peer, tname):
		_changed()


static func _rent_now(peer: int, tname: String) -> bool:
	var fee := int(Defs.FULL_TRAILER_RENT)
	if Game.wallet < fee:
		Game._toast_to(peer, "Renting the trailer costs %s a day; the ranch wallet is short." % Defs.money(fee))
		return false
	Game.wallet -= fee
	Game._mark("econ")
	rent[tname] = Game.day
	Game._announce("%s rented the %s for %s a day. Park it back at the market to give it back." % [Net.player_name(peer), name_of(tname), Defs.money(fee)])
	return true


static func _phi(peer: int, tname: String, v: float) -> void:
	if not hitch.has(tname) or v < -1.1 or Game.driver_of(String(hitch[tname])) != peer:
		return
	v = clampf(v, -HaulDefs.TOW_MAX_ANGLE, HaulDefs.TOW_MAX_ANGLE)
	if absf(float(phis.get(tname, 99.0)) - v) < 0.0005:
		return
	phis[tname] = v
	_changed()


## Host: animals that walked into a trailer tell the story once (18.4 "trailer_loaded").
static func note_loads() -> void:
	for a: Dictionary in Game.animals:
		var at := String(a.get("at", ""))
		if at.begins_with("veh:") and is_trailer(at.substr(4)) and not _loaded_noted.has(int(a.get("id", 0))):
			_loaded_noted[int(a.get("id", 0))] = true
			StoryExt.note("trailer_loaded", String(a.get("type", "")))


# ------------------------------------------------------------------ prompts (any PC)
## E at a trailer on foot (its body: renting, loading things). The hook and the tail have spots of their own.
static func trailer_prompt(t: HaulTrailer, p: Player) -> String:
	if p == null:
		return ""
	var tname := String(t.name)
	if lot.get(tname, "") == MARKET and not rent.has(tname) and t.tow == null:
		return "E: Rent the %s - %s a day (park it back here to return it)" % [name_of(tname), Defs.money(int(Defs.FULL_TRAILER_RENT))]
	return ItemsBed.prompt(t, p) if ItemsExt.ON else ""


static func trailer_use(t: HaulTrailer, p: Player) -> void:
	var line := trailer_prompt(t, p)
	if line.begins_with("E: Rent"):
		Game.request("haul_rent", [String(t.name)])
	elif ItemsExt.ON:
		ItemsBed.interact(t, p)


## E at the hook: unhitch (on the hook), or how to hitch (parked).
static func hook_prompt(t: HaulTrailer, p: Player) -> String:
	if p == null or p.carrying != "":
		return ""
	var tname := String(t.name)
	if t.tow != null:
		return "E: Unhitch the %s from %s" % [name_of(tname), name_of(String(t.tow.name))]
	if lot.get(tname, "") == MARKET and not rent.has(tname):
		return trailer_prompt(t, p)
	return "Back a pickup up to this hook, then press E in the driver's seat to hitch it"


static func hook_use(t: HaulTrailer, p: Player) -> void:
	var line := hook_prompt(t, p)
	if line.begins_with("E: Unhitch"):
		Game.request("haul_unhitch", [String(t.name)])
	elif line.begins_with("E: Rent"):
		Game.request("haul_rent", [String(t.name)])


## E at the tail: the ramp down or up. Quiet while the player leads animals (the farm's tailgate loads them)
## or holds something (it goes onto the bed instead).
static func tail_prompt(t: HaulTrailer, p: Player) -> String:
	if p == null or p.carrying != "" or not t._ramp_node:
		return ""
	var key := "lead:%d" % Net.my_id()
	for a: Dictionary in Game.animals:
		if String(a.get("at", "")) == key:
			return ""
	if lot.get(String(t.name), "") == MARKET and not rent.has(String(t.name)) and t.tow == null:
		return trailer_prompt(t, p)
	return "E: %s the ramp" % ("Raise" if ramps.has(String(t.name)) else "Lower")


static func tail_use(t: HaulTrailer, p: Player) -> void:
	var line := tail_prompt(t, p)
	if line.begins_with("E: Raise") or line.begins_with("E: Lower"):
		Game.request("haul_ramp", [String(t.name)])
	elif line.begins_with("E: Rent"):
		Game.request("haul_rent", [String(t.name)])


## The trailer whose hook is at this car's tow ball (or null). Any PC.
static func hitchable(car: Vehicle) -> HaulTrailer:
	if car == null or car is HaulTrailer or not HaulDefs.tows(String(car.vtype)) or trailer_of(String(car.name)) != "":
		return null
	var ball := car.global_transform * HaulDefs.ball(car)
	var best: HaulTrailer = null
	var best_d := HaulDefs.HITCH_REACH
	for n: Node in car.get_tree().get_nodes_in_group("haul_trailers"):
		var t := n as HaulTrailer
		if t == null or t.tow != null or hitch.has(String(t.name)):
			continue
		var cp := t.coupler_world()
		var d := Vector2(ball.x - cp.x, ball.z - cp.z).length()
		var tn := String(t.name)
		if park.has(tn):
			# just unhitched from this very car: E gets the driver out until he has driven off once (1 m) and
			# backs up to it again (this PC only - it is only about which line the driver sees)
			if d > 1.0:
				_armed[tn] = park[tn]
			var armed: Array = _armed.get(tn, [])
			if armed != park[tn]:
				continue
		if d <= best_d and absf(ball.y - cp.y) < 1.2:
			best_d = d
			best = t
	return best


## The driver's line while sitting in a car ("" = nothing of ours here).
static func drive_prompt(p: Player) -> String:
	if p == null or p.seat_index != 0 or p.seat_vehicle == null:
		return ""
	var vn := String(p.seat_vehicle.name)
	if is_grandpas(vn) and not restored and _near_garage((p.seat_vehicle as Node3D).global_position):
		return "E: Restore Grandpa's Ranchhand here - %s (full power, 8 slots)" % Defs.money(int(Defs.FULL_PICKUP_RESTORE))
	if HaulDealer.on_pad((p.seat_vehicle as Node3D).global_position):
		return "E: Ask Sleighway what they pay for the %s" % name_of(String(p.seat_vehicle.name))
	var t := hitchable(p.seat_vehicle as Vehicle)
	if t == null:
		return ""
	var tname := String(t.name)
	if lot.get(tname, "") == MARKET and not rent.has(tname):
		return "E: Hitch and rent the %s (%s a day)" % [name_of(tname), Defs.money(int(Defs.FULL_TRAILER_RENT))]
	return "E: Hitch the %s" % name_of(tname)


static func drive_use(p: Player) -> bool:
	var line := drive_prompt(p)
	if line == "":
		return false
	if line.begins_with("E: Ask Sleighway"):
		HaulDealer.open_sell(String(p.seat_vehicle.name))
		return true
	if line.begins_with("E: Restore"):
		Game.request("haul_restore", [String(p.seat_vehicle.name)])
		return true
	var t := hitchable(p.seat_vehicle as Vehicle)
	Game.request("haul_hitch", [String(p.seat_vehicle.name), String(t.name)])
	return true


## Rule checks for the unit tests: a list of failure texts, empty = all passed.
static func selftest() -> Array:
	return HaulTests.run()


## `--shot ext_haul...`: the picture tours and the two-PC checks (scripts/ext/haul/haul_shots.gd).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await HaulShots.run(mode, main, player)


# ------------------------------------------------------------------ Sleighway Motors (host)
## Every PC: vehicles the host took away are dropped here too (rows and nodes).
static func _drop_gone() -> void:
	if gone.is_empty():
		return
	var w := _world()
	for vn: String in gone:
		var row := _row(vn)
		if not row.is_empty():
			Game.vehicles.erase(row)
		Game.seats.erase(vn)
		if w and w.has_method("get_vehicle"):
			var n: Node = w.get_vehicle(vn)
			if n:
				# nobody keeps pointing at it (the player's E target, the play screen's slots)
				n.remove_from_group("interactable")
				n.remove_from_group("vehicles")
				var lp := w.get_tree().get_first_node_in_group("local_player")
				if lp and "interact_target" in lp and lp.interact_target is Node and is_instance_valid(lp.interact_target) and (lp.interact_target == n or n.is_ancestor_of(lp.interact_target)):
					lp.interact_target = null
				n.name = vn + "_gone"
				n.queue_free()


## Host: take a vehicle out of the game (everybody gets out first; a trailer comes off its hook).
static func remove_vehicle(vname: String) -> void:
	if Game.seats.has(vname):
		var arr: Array = Game.seats[vname]
		for i in arr.size():
			if int(arr[i]) != 0:
				Game._handle(int(arr[i]), "exit_vehicle", [vname])
	hitch.erase(vname)
	var t := trailer_of(vname)
	if t != "":
		var tr := _node(t) as HaulTrailer
		if tr:
			park[t] = tr.pose()
		hitch.erase(t)
	# whatever rides in it is set down: a test car hands it back on the lot's ground, anything else where it stood
	if ItemsExt.ON and not ItemsExt.bed_ids(vname).is_empty():
		var car := _node(vname)
		var at := car.global_position if car else Vector3(float(_row(vname).get("x", 0.0)), 0.0, float(_row(vname).get("z", 0.0)))
		if tests.has(vname) and HaulDealer.lot_on:
			at = HaulDealer.lot_xf * Vector3(3.0, 0.0, 7.5)
			Game._toast_to(int((tests[vname] as Array)[0]), "What you loaded into the test car is on the lot's ground.")
		at.y = MapBuilder.height(at.x, at.z)
		ItemsExt.vehicle_gone(vname, at)
	tests.erase(vname)
	_test_t.erase(vname)
	gone.append(vname)
	while gone.size() > 40:
		gone.pop_front()
	_drop_gone()
	Game.vehicles_changed.emit()
	_changed()


static func _taken_spots() -> Array:
	var out: Array = []
	for v: Dictionary in Game.vehicles:
		out.append(Game._vehicle_pos(v))
	return out


static func _near_lot(peer: int, r: float = 45.0) -> bool:
	var at := _peer_pos(peer)
	return HaulDealer.lot_on and at != Vector3.INF and Vector2(at.x - HaulDealer.lot_xf.origin.x, at.z - HaulDealer.lot_xf.origin.z).length() < r


static func _buy(peer: int, type: String) -> void:
	if not HaulDealer.sells(type) or not _near_lot(peer):
		return
	var price := HaulDealer.price_of(type)
	var need := int(Defs.RANK_REQ.get(type, 1))
	if Game.rank() < need and not Game.sandbox:
		Game._toast_to(peer, "The %s needs ranch rank %d (the ranch is rank %d)." % [HaulDealer.name_of(type), need, Game.rank()])
		return
	if Game.wallet < price:
		Game._toast_to(peer, "Not enough money: the %s costs %s." % [HaulDealer.name_of(type), Defs.money(price)])
		return
	if Game.vehicles.size() >= 30:
		Game._toast_to(peer, "The ranch can't keep more vehicles. Sell one on the We buy pad first.")
		return
	Game.wallet -= price
	var xf := HaulDealer.bay(_taken_spots())
	var v := Game._add_vehicle(type, "#c0392b" if not HaulDefs.is_trailer(type) else "#4f7a4a", xf.origin, xf.basis.get_euler().y)
	if Net.is_online():
		Game._spawn_vehicle.rpc(v)
	Game.vehicles_changed.emit()
	Game._add_xp(10)
	Game._mark("econ")
	Game._announce("%s bought a %s at Sleighway Motors! It waits in the lot." % [Net.player_name(peer), HaulDealer.name_of(type)])


static func _test(peer: int, type: String) -> void:
	if not HaulDealer.sells(type) or HaulDefs.is_trailer(type) or not _near_lot(peer):
		return
	for vn: String in tests:
		if int((tests[vn] as Array)[0]) == peer:
			return
	if not Game.seat_of(peer).is_empty() or Game.vehicles.size() >= 32:
		return
	var xf := HaulDealer.bay(_taken_spots())
	var v := Game._add_vehicle(type, "#e8e2d0", xf.origin, xf.basis.get_euler().y)
	v["fuel"] = 1.0
	if Net.is_online():
		Game._spawn_vehicle.rpc(v)
	Game.vehicles_changed.emit()
	var vn2 := String(v.name)
	tests[vn2] = [peer, TEST_SECONDS]
	_test_t[vn2] = Time.get_ticks_msec()
	Game._handle_enter(peer, vn2)
	_changed()
	Game._toast_to(peer, "Test drive: 3 minutes, stay within 600 m of the lot. Enjoy!")


## Host: the test is over (time, distance, or the driver asked): the car goes back to the lot.
static func end_test(vname: String) -> void:
	if not tests.has(vname):
		return
	remove_vehicle(vname)


## Host, once a second while a test drive runs.
static func test_tick() -> void:
	var now := Time.get_ticks_msec()
	for vn: String in tests.keys():
		var car := _node(vn)
		var over := now - int(_test_t.get(vn, now)) > (int((tests[vn] as Array)[1]) + 5) * 1000
		if car and HaulDealer.lot_on and Vector2(car.global_position.x - HaulDealer.lot_xf.origin.x, car.global_position.z - HaulDealer.lot_xf.origin.z).length() > TEST_RANGE + 60.0:
			over = true
		if over or car == null:
			end_test(vn)


## What Sleighway pays for one of the ranch's vehicles (cents).
static func sell_offer(vname: String) -> int:
	var row := _row(vname)
	if row.is_empty():
		return 0
	var total := int(HaulDealer.price_of(String(row.type)) * 0.6)
	if row.get("up") is Dictionary:
		for k: String in (row.up as Dictionary):
			if Defs.UPGRADES.has(k):
				var lv := clampi(int(row.up[k]), 0, 2)
				var levels: Array = Defs.UPGRADES[k].get("levels", [])
				for i in mini(lv, levels.size()):
					total += int(int((levels[i] as Dictionary).get("price", 0)) * 0.5)
	return total


## "" = Sleighway will buy it, else why not.
static func sell_refusal(vname: String) -> String:
	var row := _row(vname)
	if row.is_empty():
		return "That vehicle is gone."
	if is_grandpas(vname):
		return "Not Grandpa's Ranchhand - it stays with the ranch. (The garage on Motor Mile can restore it.)"
	if tests.has(vname):
		return "That one is Sleighway's own test car."
	if lot.has(vname):
		return "That trailer belongs to the livestock market."
	if trailer_of(vname) != "":
		return "Unhitch the trailer first."
	if _animals_in(vname) > 0 or (ItemsExt.ON and not ItemsExt.bed_ids(vname).is_empty()):
		return "Unload it first: there are still things or animals in it."
	return ""


static func _sell(peer: int, vname: String) -> void:
	var car := _node(vname)
	if car == null or not HaulDealer.on_pad(car.global_position):
		return
	var drv := Game.driver_of(vname)
	if drv != 0 and drv != peer:
		return
	if drv == 0:
		var at := _peer_pos(peer)
		if at == Vector3.INF or at.distance_to(car.global_position) > 8.0:
			return
	var why := sell_refusal(vname)
	if why != "":
		Game._toast_to(peer, why)
		return
	var pay := sell_offer(vname)
	var what := name_of(vname)
	remove_vehicle(vname)
	Game.wallet += pay
	Game._mark("econ")
	Game._announce("%s sold the %s to Sleighway Motors for %s." % [Net.player_name(peer), what, Defs.money(pay)])


# ------------------------------------------------------------------ Wrench & Wreath restores Grandpa's pickup (12.1)
static func garage_spot() -> Vector3:
	if MapPlan.on() and not MapPlan.place("garage").is_empty():
		return MapPlan.door("garage")
	if Settings.cl_yard or not MapBuilder.SHOP_SPOTS.has("garage"):
		return Vector3.INF
	var g: Array = MapBuilder.SHOP_SPOTS.garage
	return Vector3(float(g[0]), 0.0, float(g[1]))


static func _near_garage(pos: Vector3) -> bool:
	var g := garage_spot()
	return g != Vector3.INF and Vector2(pos.x - g.x, pos.z - g.z).length() < 30.0


static func _restore(peer: int, vname: String) -> void:
	var car := _node(vname)
	if car == null or not is_grandpas(vname) or restored or Game.driver_of(vname) != peer or not _near_garage(car.global_position):
		return
	var fee := int(Defs.FULL_PICKUP_RESTORE)
	if Game.wallet < fee:
		Game._toast_to(peer, "Restoring Grandpa's pickup costs %s." % Defs.money(fee))
		return
	Game.wallet -= fee
	restored = true
	var row := _row(vname)
	row["color"] = "#3d6b4f"
	car.set_paint(Color("#3d6b4f"))
	if Net.is_online():
		Game._sync_paint.rpc(vname, "#3d6b4f")
	Game._mark("econ")
	Game._announce("Wrench & Wreath restored Grandpa's Ranchhand: full power, 8 slots, and his brass plate still on the tailgate.")
	_changed()


# ------------------------------------------------------------------ the wheelbarrow (12.4)
## The node a towed row gets (world.gd asks): a wheelbarrow or a trailer.
static func new_node(type: String) -> Vehicle:
	if type == HaulDefs.BARROW:
		return HaulBarrow.new()
	return HaulTrailer.new()


static func pushed_by(peer: int) -> String:
	for b: String in push:
		if int(push[b]) == peer:
			return b
	return ""


static func barrow_prompt(b: HaulBarrow, p: Player) -> String:
	if p == null:
		return ""
	var bn := String(b.name)
	var by := int(push.get(bn, 0))
	if by == Net.my_id():
		return "E: Let go of the wheelbarrow"
	if by != 0:
		return ""
	var items_line := ItemsBed.prompt(b, p) if ItemsExt.ON else ""
	if items_line != "":
		return items_line
	if p.carrying != "":
		return ""
	var loc := b.global_transform.affine_inverse() * p.global_position
	if loc.z > 0.2:
		return "E: Push the wheelbarrow (2 slots, or one heavy thing)"
	return ""


static func barrow_use(b: HaulBarrow, p: Player) -> void:
	var line := barrow_prompt(b, p)
	if line.begins_with("E: Push") or line.begins_with("E: Let go"):
		Game.request("haul_push", [String(b.name)])
	elif ItemsExt.ON:
		ItemsBed.interact(b, p)


static func _push(peer: int, bname: String) -> void:
	var b := _node(bname) as HaulBarrow
	if b == null:
		return
	var by := int(push.get(bname, 0))
	if by == peer:
		push.erase(bname)
		park[bname] = b.pose()
		var row := _row(bname)
		row["x"] = b.global_position.x
		row["y"] = b.global_position.y
		row["z"] = b.global_position.z
		row["yaw"] = b.global_rotation.y
		_changed()
		return
	var at := _peer_pos(peer)
	if by != 0 or at == Vector3.INF or at.distance_to(b.handles_world()) > 2.6 or Game.carry.has(peer) or pushed_by(peer) != "":
		return
	if not Game.seat_of(peer).is_empty():
		return
	push[bname] = peer
	park.erase(bname)
	_changed()


## Is any vehicle (its middle) closer than `r` metres to this spot? A car is up to 5 m long: 6 m keeps a thing
## at least 3 m off its doors.
static func _near_a_vehicle(x: float, z: float, r: float) -> bool:
	for v: Dictionary in Game.vehicles:
		var vp := Game._vehicle_pos(v)
		if Vector2(vp.x - x, vp.z - z).length() < r:
			return true
	return false


# ------------------------------------------------------------------ Grandpa's pickup parks with its doors clear
const DOOR_CLEAR := 3.5     # nothing else to press E at within this of the pickup's doors


## The two door spots of a car standing at xf (world): where a player stands to get in.
static func door_spots(xf: Transform3D) -> Array:
	return [xf * Vector3(-1.7, 0.0, -0.4), xf * Vector3(1.7, 0.0, -0.4)]


## Is anything else a player presses E at (a storage door, a feed store, a wheelbarrow ...) closer than
## DOOR_CLEAR to a door of a car standing at xf? The car itself (and what hangs on it) does not count.
static func doors_clear(xf: Transform3D, car: Node = null) -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return true
	var doors := door_spots(xf)
	for n: Node in tree.get_nodes_in_group("interactable"):
		var n3 := n as Node3D
		if n3 == null or not n3.is_inside_tree():
			continue
		if car != null and (n3 == car or car.is_ancestor_of(n3)):
			continue
		if n3 is Vehicle:
			continue   # another car is not "something to press E at" here; the spot search keeps cars apart
		for d: Vector3 in doors:
			if Vector2(n3.global_position.x - d.x, n3.global_position.z - d.z).length() < DOOR_CLEAR:
				return false
	return true


## A spot near `c` (same heading as `yaw`) where a car stands on ranch land, clear of other cars, with both
## doors clear. Vector3.INF when none is found within `max_r` metres.
static func clear_spot(c: Vector3, yaw: float, max_r: float = 14.0, car: Node = null) -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	for ring in int(max_r / 1.5) + 1:
		var n := maxi(1, ring * 8)
		for i in n:
			var a := TAU * float(i) / float(n)
			var x := c.x + cos(a) * float(ring) * 1.5
			var z := c.z + sin(a) * float(ring) * 1.5
			if RanchSpots.blocked(x, z, 2.6) or not RanchSpots.is_land(x, z, 2.6):
				continue
			var taken := false
			for v: Dictionary in Game.vehicles:
				var node := _node(String(v.get("name", "")))
				if node == car:
					continue
				var vp := Game._vehicle_pos(v)
				if Vector2(vp.x - x, vp.z - z).length() < 5.5:
					taken = true
					break
			if taken:
				continue
			var p := Vector3(x, MapBuilder.height(x, z), z)
			if doors_clear(Transform3D(b, p), car):
				return p
	return Vector3.INF


static var _parked_checked := false


## Host, a moment after the world is built: if Grandpa's pickup stands with a door right at something else to
## press E at (the barn's feed store, the storage door ...), it is moved to the nearest clear spot, so E at its
## door always offers the pickup. Once per session; a pickup somebody drives is left alone.
static func clear_grandpas_doors() -> void:
	if _parked_checked:
		return
	_parked_checked = true
	var car := _node(old)
	if car == null or car is HaulTrailer or Game.driver_of(old) != 0 or trailer_of(old) != "":
		return
	if doors_clear(car.global_transform, car):
		return
	var yaw := car.global_rotation.y
	var to := clear_spot(car.global_position, yaw, 18.0, car)
	if to == Vector3.INF:
		print("[haul] Grandpa's pickup: no clear spot near ", car.global_position.snapped(Vector3(0.1, 0.1, 0.1)))
		return
	var xf := Transform3D(Basis(Vector3.UP, yaw), to + Vector3(0, 0.6, 0))
	var w := _world()
	if w and w.has_method("tow_vehicle"):
		w.tow_vehicle(old, xf.origin, yaw)
	var row := _row(old)
	row["x"] = xf.origin.x
	row["y"] = xf.origin.y
	row["z"] = xf.origin.z
	row["yaw"] = yaw
	print("[haul] Grandpa's pickup moved %.1f m so its doors are clear of other things to press E at" % car.global_position.distance_to(xf.origin))
