class_name FarmLead
extends RefCounted
## Farm seat: big animals on a lead rope (docs/full/GAME_DESIGN.md 8.2, 8.4). A pig, sheep, goat, cow or steer
## follows its player two metres behind: from the market yard home, from one house to another, to the market to
## be sold alive, or (package 5) to the butcher post. The row's "at" is "lead:<peer>".
## Requests (the host decides; the player must stand there):
##   farm_lead [animal id]     take it on the rope (at the market, at its house, or where it stands loose)
##   farm_unlead [house id]    the animals on your rope walk into this house (it must take them and have room)
##   farm_letgo []             X: let go of the rope - it stands where it is ("loose") until somebody leads it on
##   farm_sell []              at the market yard: sell the animals on your rope alive ("Keeps" ones are refused)
##   farm_load [vehicle]       at the tailgate: the animals on your rope walk up into the pickup bed or trailer
##   farm_unload [house id]    at a house, a vehicle parked within 20 m: its animals walk into the house
##   farm_rack [vehicle]       at a pickup's tailgate: fit a stock rack ($120, once per pickup; saved)
## Riding animals are "veh:<vehicle name>"; every PC draws them standing in the bed (Animal._ride).
## Other seats: FarmLead.led_by(peer) -> [animal rows] (the hunting seat's butcher post reads it).

const MAX_LEAD := 2          # animals one player leads at once
const REACH := 4.0           # metres from the animal to take its rope
const BEHIND := 2.0          # it walks this far behind the player
const LOST := 40.0           # further than this from its player (he drove off): it is tied up where it stands


static func is_big(type: String) -> bool:
	var k := FarmHouses.kind_of(type)
	return k != "coop" and k != "hive"


static func leader_of(a: Dictionary) -> int:
	var at := String(a.get("at", ""))
	return at.substr(5).to_int() if at.begins_with("lead:") else 0


## The animals on this player's rope (rows). Any PC.
static func led_by(peer: int) -> Array:
	var out: Array = []
	var key := "lead:%d" % peer
	for a: Dictionary in Game.animals:
		if String(a.get("at", "")) == key:
			out.append(a)
	return out


## "" when this player may take this animal on the rope, else why not. Any PC.
static func lead_reason(peer: int, a: Dictionary) -> String:
	if a.is_empty() or not is_big(String(a.type)):
		return "-"
	var at := String(a.get("at", "house"))
	if not (at == "market" or at == "house" or at == "loose"):
		return "-"
	if led_by(peer).size() >= MAX_LEAD:
		return "You lead %d animals already. Bring them home first." % MAX_LEAD
	if Game.carry.has(peer):
		return "Your hands are full. Put that down first (X)."
	return ""


static func handle(peer: int, action: String, args: Array) -> bool:
	match action:
		"farm_lead":
			_lead(peer, Game._int_arg(args, 0, 1, 1 << 30))
		"farm_unlead":
			_unlead(peer, Game._str_arg(args, 0))
		"farm_letgo":
			let_go(peer)
		"farm_sell":
			_sell(peer)
		"farm_load":
			_load(peer, Game._str_arg(args, 0))
		"farm_unload":
			_unload(peer, Game._str_arg(args, 0))
		"farm_rack":
			_rack(peer, Game._str_arg(args, 0))
		_:
			return false
	return true


static var _test_at: Dictionary = {}    # selftest: animal id -> where it stands


static func _node_pos(id: int) -> Vector3:
	if _test_at.has(id):
		return _test_at[id]
	var w: Node = Game.get_tree().get_first_node_in_group("world") if Game.is_inside_tree() else null
	if w == null:
		return Vector3.INF
	var n := (w.get("animal_nodes") as Dictionary).get(id) as Node3D
	return n.global_position if n != null else Vector3.INF


static func _lead(peer: int, id: int) -> void:
	var a := FarmExt.animal(id)
	var why := lead_reason(peer, a)
	if why != "":
		if why != "-":
			FarmExt._say(peer, why)
		return
	var at := FarmHouses.peer_pos(peer)
	var ap := _node_pos(id)
	if at == Vector3.INF or ap == Vector3.INF or Vector2(at.x - ap.x, at.z - ap.z).length() > REACH + FarmHouses.LAG:
		return
	a["from"] = FarmHouses.house_of(a) if String(a.get("at", "house")) == "house" else String(a.get("at", "house"))
	a["at"] = "lead:%d" % peer
	a["house"] = ""
	a.erase("lx")
	a.erase("lz")
	Game._mark("animals")
	var home := FarmHouses.pick_for(String(a.type))
	var tip := "walk it to %s and let it in (E there)" % ("the " + FarmHouses.label(home) if home != "" else FarmHouses.needs_text(String(a.type)) + " (build one first)")
	FarmExt._say(peer, "%s is on your rope: %s. X lets go." % [Game.cap_first(Game.animal_label(a)), tip])


## The led animals that this house takes, and how many of them fit. Any PC.
static func fits(peer: int, id: String) -> Array:
	var out: Array = []
	if not FarmHouses.exists(id):
		return out
	var room := FarmHouses.room(id)
	for a: Dictionary in led_by(peer):
		if out.size() < room and FarmHouses.takes(id, String(a.type)):
			out.append(a)
	return out


static func _unlead(peer: int, id: String) -> void:
	if not FarmHouses.exists(id) or not FarmHouses.near_house(peer, id, 4.0):
		return
	var rows := fits(peer, id)
	if rows.is_empty():
		var led := led_by(peer)
		if not led.is_empty():
			if FarmHouses.room(id) <= 0:
				FarmExt._say(peer, "The %s is full (%d of %d)." % [FarmHouses.label(id), FarmHouses.count_in(id), FarmHouses.cap(id)])
			else:
				FarmExt._say(peer, "The %s is not for %s. It needs %s." % [FarmHouses.label(id), Defs.animal_plural(String(led[0].type)), FarmHouses.needs_text(String(led[0].type))])
		return
	var now := Game.abs_hours()
	for a: Dictionary in rows:
		var from := String(a.get("from", ""))
		a["at"] = "house"
		a["house"] = id
		a.erase("from")
		if from == "market" or from == "":
			a["next"] = maxf(Game._num(a.get("next"), 0.0), now + 1.0)      # it settles in first
		StoryExt.note("home", String(a.type), 1, peer)
		StoryExt.note("housed", String(a.type), 1, peer)
	Game._add_xp(3 * rows.size())
	Game._mark("animals")
	var tip := "" if FarmHouses.content_house(id, now) else " It needs feed and water there."
	FarmExt._tell_all("%s brought %s into the %s.%s" % [Net.player_name(peer), FarmMarket.herd_text(rows), FarmHouses.label(id), tip])


## Host: X (or the player left, or drove off): the animals on the rope stand where they are, loose, until
## somebody takes the rope again. They never run away and never come to harm.
static func let_go(peer: int) -> bool:
	var rows := led_by(peer)
	if rows.is_empty():
		return false
	var at := FarmHouses.peer_pos(peer)
	for a: Dictionary in rows:
		var p := _node_pos(int(a.id))
		if p == Vector3.INF:
			p = at if at != Vector3.INF else FarmMarket.yard_center()
		a["at"] = "loose"
		a["lx"] = snappedf(p.x, 0.1)
		a["lz"] = snappedf(p.z, 0.1)
		a.erase("from")
	Game._mark("animals")
	return true


## What the market pays for an animal alive (home-bred a quarter more, as before). Any PC.
static func price(a: Dictionary) -> int:
	return Game.animal_value(a)


static func _sell(peer: int) -> void:
	if not FarmMarket.near(peer):
		return
	var rows := led_by(peer)
	if rows.is_empty():
		return
	var total := 0
	var sold: Array = []
	for a: Dictionary in rows:
		if is_same(a.get("keeps"), true):
			FarmExt._say(peer, "%s is marked Keeps (the heart on the card): not for sale." % Game.cap_first(Game.animal_label(a)))
			continue
		total += price(a)
		sold.append(a)
	if sold.is_empty():
		return
	for a: Dictionary in sold:
		Game.animals.erase(a)
	Game.wallet += total
	Game._add_xp(5 * sold.size())
	Game._mark("animals")
	Game._mark("econ")
	for a: Dictionary in sold:
		StoryExt.note("sold", String(a.type), 1, peer)
	FarmExt._tell_all("%s sold %s alive at the market for %s." % [Net.player_name(peer), FarmMarket.herd_text(sold), Defs.money(total)])


## Host, twice a second: animals whose player has left the game, or is far away (he drove off without them),
## are let go where they stand.
static func tick() -> bool:
	var changed := tick_vehicles()
	var peers := {}
	for a: Dictionary in Game.animals:
		var lp := leader_of(a)
		if lp > 0:
			peers[lp] = true
	for lp: int in peers:
		var at := FarmHouses.peer_pos(lp)
		if at == Vector3.INF:
			changed = let_go(lp) or changed
			continue
		for a: Dictionary in led_by(lp):
			var ap := _node_pos(int(a.id))
			if ap != Vector3.INF and Vector2(ap.x - at.x, ap.z - at.z).length() > LOST:
				changed = let_go(lp) or changed
				break
	return changed


# ------------------------------------------------------------------ in a vehicle (8.2)
## Cows and horses are "large": only a stock trailer takes them.
static func is_large(type: String) -> bool:
	var k := FarmHouses.kind_of(type)
	return k == "cow" or k == "stable"


const RACK_PRICE := 12000            # the stock rack for a pickup bed (8.2)
static var racks: Dictionary = {}    # vehicle name -> true: this pickup has a stock rack (saved, sent to friends)


static func is_pickup(vtype: String) -> bool:
	return vtype == "bramble" or vtype == "bramble_old"


## Can this kind of vehicle carry animals at all (a stock trailer; a pickup once it has a rack)?
static func carries_animals(vtype: String) -> bool:
	return is_pickup(vtype) or (Defs.FULL_TRAILERS.has(vtype) and int(Defs.FULL_TRAILERS[vtype].get("small", 0)) > 0)


## [places for pigs, sheep and goats, places for cows] of a vehicle type. A large animal takes two small places.
static func room_of_type(vtype: String) -> Array:
	if Defs.FULL_TRAILERS.has(vtype):
		var r: Dictionary = Defs.FULL_TRAILERS[vtype]
		return [int(r.get("small", 0)), int(r.get("big", 0))]
	if is_pickup(vtype):
		return [2, 0]          # the pickup bed with a stock rack
	return [0, 0]


## The same for one vehicle: a pickup without its rack takes no animals.
static func room_of(vname: String) -> Array:
	var t := vtype_of(vname)
	if is_pickup(t) and not racks.has(vname):
		return [0, 0]
	return room_of_type(t)


static func needs_rack(vname: String) -> bool:
	return is_pickup(vtype_of(vname)) and not racks.has(vname)


static func _rack(peer: int, vname: String) -> void:
	var vp := _veh_pos(vname)
	if vp == Vector3.INF or not FarmHouses.in_reach(peer, vp, 6.5) or not needs_rack(vname) or racks.size() >= 32:
		return
	if Game.wallet < RACK_PRICE:
		FarmExt._say(peer, "A stock rack costs %s." % Defs.money(RACK_PRICE))
		return
	Game.wallet -= RACK_PRICE
	racks[vname] = true
	Game._mark("econ")
	Game.ext_sync("farm")
	FarmExt._say(peer, "A stock rack is fitted to the pickup (%s): 2 pigs, sheep or goats ride in the bed now." % Defs.money(RACK_PRICE))


static func state() -> Array:
	var out: Array = []
	for k: String in racks:
		if vtype_of(k) != "" or not Game.is_inside_tree():
			out.append(k)
	return out


static func apply_state(v: Variant) -> void:
	racks = {}
	if v is Array:
		for k: Variant in (v as Array):
			if k is String and (k as String).length() <= 32 and racks.size() < 32:
				racks[String(k)] = true


## What a player calls this vehicle or trailer (the hauling seat's names when it is there: HaulExt.name_of).
static var _haul: Script = null


static func vehicle_name(vname: String) -> String:
	if _haul == null and ResourceLoader.exists("res://scripts/ext/haul_ext.gd"):
		_haul = load("res://scripts/ext/haul_ext.gd") as Script
	if _haul != null and _haul.has_method("name_of"):
		var nm := String(_haul.call("name_of", vname))
		if nm != "" and nm != "vehicle":
			return nm
	var t := vtype_of(vname)
	if Defs.FULL_TRAILERS.has(t):
		return String(Defs.FULL_TRAILERS[t].get("name", "trailer"))
	return String(Defs.VEHICLES.get(t, {}).get("name", "vehicle"))


static func vtype_of(vname: String) -> String:
	for v: Dictionary in Game.vehicles:
		if String(v.get("name", "")) == vname:
			return String(v.get("type", ""))
	return ""


static func riding(vname: String) -> Array:
	var out: Array = []
	var key := "veh:%s" % vname
	for a: Dictionary in Game.animals:
		if String(a.get("at", "")) == key:
			out.append(a)
	return out


## The led animals that fit into this vehicle now (any PC).
static func load_fits(peer: int, vname: String) -> Array:
	var room := room_of(vname)
	var used := 0
	var large := 0
	for a: Dictionary in riding(vname):
		used += 2 if is_large(String(a.type)) else 1
		large += 1 if is_large(String(a.type)) else 0
	var out: Array = []
	for a: Dictionary in led_by(peer):
		var big := is_large(String(a.type))
		var need := 2 if big else 1
		if (big and large >= int(room[1])) or used + need > int(room[0]):
			continue
		used += need
		large += 1 if big else 0
		out.append(a)
	return out


static func _veh_pos(vname: String) -> Vector3:
	for v: Dictionary in Game.vehicles:
		if String(v.get("name", "")) == vname:
			return Game._vehicle_pos(v) if Game.is_inside_tree() else Vector3(float(v.get("x", 0.0)), 0.0, float(v.get("z", 0.0)))
	return Vector3.INF


static func _load(peer: int, vname: String) -> void:
	var vp := _veh_pos(vname)
	if vp == Vector3.INF or not FarmHouses.in_reach(peer, vp, 6.5):
		return
	var rows := load_fits(peer, vname)
	if rows.is_empty():
		if not led_by(peer).is_empty():
			FarmExt._say(peer, "No room for %s in there. A pickup takes 2 pigs, sheep or goats; cows ride in a stock trailer." % FarmMarket.herd_text(led_by(peer)))
		return
	for a: Dictionary in rows:
		a["at"] = "veh:%s" % vname
		a.erase("lx")
		a.erase("lz")
	Game._mark("animals")
	FarmExt._say(peer, "%s walked up into the %s. Drive home, park by its house and let it out there (E)." % [Game.cap_first(FarmMarket.herd_text(rows)), vehicle_name(vname)])


## The animals in vehicles parked at this house that it takes (any PC): [[row, vehicle name], ...].
static func parked_at(id: String) -> Array:
	var out: Array = []
	if not FarmHouses.exists(id):
		return out
	var c := FarmHouses.center(id)
	var y := FarmHouses.yard(id)
	var reach := FarmMarket.UNLOAD_R + maxf(y.size.x, y.size.y) * 0.5
	var seen := {}
	for a: Dictionary in Game.animals:
		var at := String(a.get("at", ""))
		if not at.begins_with("veh:"):
			continue
		var vname := at.substr(4)
		if not seen.has(vname):
			var vp := _veh_pos(vname)
			seen[vname] = vp != Vector3.INF and Vector2(vp.x - c.x, vp.z - c.z).length() <= reach
		if bool(seen[vname]):
			out.append(a)
	return out


static func _unload(peer: int, id: String) -> void:
	if not FarmHouses.exists(id) or not FarmHouses.near_house(peer, id, 4.0):
		return
	var room := FarmHouses.room(id)
	var moved: Array = []
	for a: Dictionary in parked_at(id):
		if moved.size() < room and FarmHouses.takes(id, String(a.type)):
			moved.append(a)
	if moved.is_empty():
		return
	var now := Game.abs_hours()
	for a: Dictionary in moved:
		a["at"] = "house"
		a["house"] = id
		a["next"] = maxf(Game._num(a.get("next"), 0.0), now + 1.0)
		StoryExt.note("home", String(a.type), 1, peer)
		StoryExt.note("housed", String(a.type), 1, peer)
	Game._add_xp(3 * moved.size())
	Game._mark("animals")
	var tip := "" if FarmHouses.content_house(id, now) else " It needs feed and water there."
	FarmExt._tell_all("%s let %s out into the %s.%s" % [Net.player_name(peer), FarmMarket.herd_text(moved), FarmHouses.label(id), tip])


## Host: animals in a vehicle that is gone (sold, taken back) stand loose by the ranch parking.
static func tick_vehicles() -> bool:
	var changed := false
	for a: Dictionary in Game.animals:
		var at := String(a.get("at", ""))
		if at.begins_with("veh:") and vtype_of(at.substr(4)) == "":
			var p := Spots.at("parking")
			a["at"] = "loose"
			a["lx"] = snappedf(p.x + randf_range(-3.0, 3.0), 0.1)
			a["lz"] = snappedf(p.z + randf_range(-3.0, 3.0), 0.1)
			changed = true
	return changed
