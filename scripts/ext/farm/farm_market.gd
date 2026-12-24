class_name FarmMarket
extends RefCounted
## Farm seat: Bramble Livestock Market. A bought animal WAITS in the market yard with the ranch's tag
## ("at": "market") until somebody brings it home:
##   - birds: E at the yard packs up to four into a poultry crate (a hand item that rides in a pickup bed);
##     E at a chicken house with room lets them out - from the crate in your hands, or from every crate on a
##     pickup parked within 20 m of the house. The empty crate stays yours and is filled again at the market.
##   - or "deliver it for me" at the yard: for a fee they stand in the right house at 06:00 next morning
##     (needs a house with room)
## A LOOSE bird ("at": "loose", near the spot "lx", "lz" - Grandpa's two hens at the run-down start) is caught
## with E and carried in the arms like a crate of one; X lets it go again where you stand.
## Requests (host decides): farm_crate [] / farm_uncrate [house id] / farm_back [] / farm_deliver [] /
## farm_catch [animal id] / farm_release [].
## The yard's place comes from the map's spot table (Spots "market_yard", else beside "market_ramp").

const YARD := Vector2(9.0, 6.0)      # the holding pen
const REACH := 5.0                   # from the yard's edge
const MAX_WAITING := 16              # animals that may wait at the market at once
const MAX_CRATE := 999
const DELIVER_HOUR := 6.0
const UNLOAD_R := 20.0               # a vehicle this close to a house can be unloaded into it

static var next_crate := 1           # crate numbers are handed out in a row (saved with the farm seat's state)
static var for_sale: Dictionary = {} # crate number -> true: birds from home in it, to be sold alive (8.4; saved)


static func yard_center() -> Vector3:
	var c := RanchSpots.GATE + Vector3(22.0, 0.0, 16.0)    # the yard test world has no town: a market beside the ranch gate
	if Spots.has("market_yard"):
		c = Spots.at("market_yard")
	elif Spots.has("market_ramp"):
		c = Spots.at("market_ramp") + Vector3(-12.5, 0.0, 2.0)
	c.y = MapBuilder.height(c.x, c.z) if Game.is_inside_tree() else 0.0
	return c


static func yard() -> Rect2:
	var c := yard_center()
	return Rect2(c.x - YARD.x * 0.5, c.z - YARD.y * 0.5, YARD.x, YARD.y)


static func near(peer: int) -> bool:
	var at := FarmHouses.peer_pos(peer)
	return at != Vector3.INF and yard().grow(REACH + FarmHouses.LAG).has_point(Vector2(at.x, at.z))


static func at_of(a: Dictionary) -> String:
	return String(a.get("at", "house"))


## Animals waiting at the market (birds_only: those that fit a crate).
static func waiting(birds_only: bool = false) -> Array:
	var out: Array = []
	for a: Dictionary in Game.animals:
		if at_of(a) == "market" and (not birds_only or FarmHouses.is_bird(String(a.type))):
			out.append(a)
	return out


static func in_crate(n: int) -> Array:
	var out: Array = []
	if n <= 0:
		return out
	var key := "crate:%d" % n
	for a: Dictionary in Game.animals:
		if at_of(a) == key:
			out.append(a)
	return out


static func _free_crate_no() -> int:
	var used := {} if FarmHands.items_live() else FarmHands.old_crates_alive()
	for a: Dictionary in Game.animals:
		var at := at_of(a)
		if at.begins_with("crate:"):
			used[at.substr(6).to_int()] = true
	for i in MAX_CRATE:
		var n := 1 + (next_crate - 1 + i) % MAX_CRATE
		if not used.has(n):
			next_crate = 1 + n % MAX_CRATE
			return n
	return 0


## The crates with birds in them on vehicles parked at this house: [crate number, ...] (any PC).
static func crates_parked_at(id: String) -> Array:
	var out: Array = []
	var c := FarmHouses.center(id)
	var y := FarmHouses.yard(id)
	var reach := UNLOAD_R + maxf(y.size.x, y.size.y) * 0.5
	for v: Dictionary in Game.vehicles:
		var vname := String(v.get("name", ""))
		var crates := FarmHands.crates_in(vname)
		if crates.is_empty():
			continue
		var pos: Vector3 = Game._vehicle_pos(v) if Game.is_inside_tree() else Vector3(float(v.get("x", 0.0)), 0.0, float(v.get("z", 0.0)))
		if Vector2(pos.x - c.x, pos.z - c.z).length() > reach:
			continue
		for n: int in crates:
			if not in_crate(n).is_empty():
				out.append(n)
	return out


## "4 hens", "2 hens and 1 duck", "nothing".
static func herd_text(rows: Array) -> String:
	var by := {}
	var order: Array = []
	for a: Dictionary in rows:
		var t := String(a.type)
		if not by.has(t):
			by[t] = 0
			order.append(t)
		by[t] = int(by[t]) + 1
	var parts: Array = []
	for t: String in order:
		var n := int(by[t])
		parts.append("%d %s" % [n, Defs.animal_name(t) if n == 1 else Defs.animal_plural(t)])
	return Defs.list_text(parts) if not parts.is_empty() else "nothing"


## What a carried crate is called: "a poultry crate (4 chickens)".
static func crate_text(n: int, in_arms: bool = false) -> String:
	var rows := in_crate(n)
	if in_arms:
		return Game.animal_label(rows[0]) if not rows.is_empty() else "a bird"
	return "an empty poultry crate" if rows.is_empty() else "a poultry crate (%s)" % herd_text(rows)


## The fee for "deliver it for me": one fee for all the birds, one per big animal.
static func delivery_fee(rows: Array) -> int:
	var fee := 0
	var birds := false
	for a: Dictionary in rows:
		if FarmHouses.is_bird(String(a.type)):
			birds = true
		else:
			fee += Defs.FULL_DELIVERY_BIG
	return fee + (Defs.FULL_DELIVERY_BIRDS if birds else 0)


## Waiting animals that have a house with room right now -> [[row, house id], ...]. Each goes to the house
## of its kind with the most room left (room is counted as we go; a built house wins a tie against a map pen).
static func deliverable() -> Array:
	var out: Array = []
	var left := {}
	var houses := FarmHouses.ids()
	houses.reverse()
	for a: Dictionary in waiting():
		var t := String(a.type)
		var best := ""
		for id: String in houses:
			if not FarmHouses.takes(id, t):
				continue
			if not left.has(id):
				left[id] = FarmHouses.room(id)
			# a house the players built for them comes first; among equals the one with the most room
			if int(left[id]) > 0 and (best == "" or (FarmHouses.is_fixed(best) and not FarmHouses.is_fixed(id)) 					or (FarmHouses.is_fixed(best) == FarmHouses.is_fixed(id) and int(left[id]) > int(left[best]))):
				best = id
		if best != "":
			left[best] = int(left[best]) - 1
			out.append([a, best])
	return out


# ------------------------------------------------------------------ requests (host only)
static func handle(peer: int, action: String, args: Array) -> bool:
	match action:
		"farm_crate":
			_crate(peer)
		"farm_back":
			_back(peer)
		"farm_uncrate":
			_uncrate(peer, Game._str_arg(args, 0))
		"farm_deliver":
			_deliver(peer)
		"farm_catch":
			_catch(peer, Game._int_arg(args, 0, 1, 1 << 30))
		"farm_release":
			release(peer)
		"farm_encrate":
			_encrate(peer, Game._str_arg(args, 0))
		"farm_sellcrate":
			_sell_crate(peer)
		_:
			return false
	return true


## Host: a loose animal of the ranch (the run-down start puts Grandpa's two hens out). Returns its id.
static func add_loose(type: String, name: String, pos: Vector3) -> int:
	if not Defs.ANIMALS.has(type) or Game.animals.size() >= Defs.FULL_ANIMAL_CAP:
		return 0
	var a: Dictionary = Game._add_animal(type)
	a["at"] = "loose"
	a["lx"] = snappedf(pos.x, 0.1)
	a["lz"] = snappedf(pos.z, 0.1)
	a["name"] = Game.clean_animal_name(name)
	a["keeps"] = String(a.name) != ""
	Game._mark("animals")
	return int(a.id)


static func loose_rect(a: Dictionary) -> Rect2:
	return Rect2(Game._num(a.get("lx"), 0.0) - 3.5, Game._num(a.get("lz"), 0.0) - 3.5, 7.0, 7.0)


static func _catch(peer: int, id: int) -> void:
	var a := FarmExt.animal(id)
	if a.is_empty() or at_of(a) != "loose" or not FarmHouses.is_bird(String(a.type)):
		return
	var at := FarmHouses.peer_pos(peer)
	if at == Vector3.INF or not loose_rect(a).grow(2.5 + FarmHouses.LAG).has_point(Vector2(at.x, at.z)):
		return
	if not FarmHands.hands_free(peer):
		FarmExt._say(peer, "Your hands are full. Put that down first (X).")
		return
	var n := _free_crate_no()
	if n <= 0:
		return
	a["at"] = "crate:%d" % n
	Game._mark("animals")
	Game._flush()
	if not FarmHands.give_crate(peer, n, FarmHands.BIRD):
		a["at"] = "loose"
		Game._mark("animals")
		return
	StoryExt.note("caught", String(a.type), 1, peer)
	FarmExt._say(peer, "You caught %s. Carry her to the coop and let her go there (E). X sets her down." % Game.animal_label(a))


## Host: the bird in a player's arms is set down where he stands and runs loose there. True = it was one.
static func release(peer: int) -> bool:
	if not FarmHands.holds_bird(peer):
		return false
	var at := FarmHouses.peer_pos(peer)
	for a: Dictionary in in_crate(FarmHands.held_crate(peer)):
		a["at"] = "loose"
		if at != Vector3.INF:
			a["lx"] = snappedf(at.x, 0.1)
			a["lz"] = snappedf(at.z, 0.1)
	Game._mark("animals")
	Game._flush()
	FarmHands.drop_crate(peer)
	return true


static func _crate(peer: int) -> void:
	if not near(peer):
		return
	var birds := waiting(true)
	if birds.is_empty():
		FarmExt._say(peer, "None of your birds are waiting here. Buy hens inside the shop first.")
		return
	if FarmHands.holds_bird(peer):
		FarmExt._say(peer, "Your hands are full. Set the bird down first (X).")
		return
	var own := FarmHands.held_crate(peer)        # an empty crate you brought along is filled again
	if own <= 0 and not FarmHands.hands_free(peer):
		FarmExt._say(peer, "Your hands are full. Put that down first (X) - a poultry crate takes both hands.")
		return
	var n := own if own > 0 else _free_crate_no()
	if n <= 0:
		return
	var took: Array = birds.slice(0, FarmHands.CRATE_BIRDS - in_crate(n).size())
	if took.is_empty():
		FarmExt._say(peer, "This crate is full: four birds fit in one.")
		return
	for a: Dictionary in took:
		a["at"] = "crate:%d" % n
	Game._mark("animals")
	Game._flush()      # the birds are in the crate before the crate shows up in the hands
	if own > 0:
		FarmHands.refresh_crate(peer)
	elif not FarmHands.give_crate(peer, n):
		for a: Dictionary in took:
			a["at"] = "market"
		Game._mark("animals")
		FarmExt._say(peer, "Your hands are full. Put that down first (X).")
		return
	var left := birds.size() - took.size()
	FarmExt._say(peer, "%s in the crate%s. Load it on a pickup (E at the truck) and let them out at your chicken house." % [Game.cap_first(herd_text(took)), "" if left <= 0 else " - %d more wait here" % left])


## Put the birds of a carried crate back into the market yard.
static func _back(peer: int) -> void:
	var n := FarmHands.held_crate(peer)
	if n <= 0 or not near(peer) or FarmHands.holds_bird(peer) or for_sale.has(n):
		return
	var rows := in_crate(n)
	for a: Dictionary in rows:
		a["at"] = "market"
		a["house"] = ""
	Game._mark("animals")
	Game._flush()
	FarmHands.refresh_crate(peer)
	if not rows.is_empty():
		FarmExt._say(peer, "%s back in the market yard." % Game.cap_first(herd_text(rows)))


## Let the birds out at a house: those of the crate in the player's hands, else those of every crate on a
## vehicle parked at the house.
static func _uncrate(peer: int, id: String) -> void:
	if not FarmHouses.exists(id) or not FarmHouses.near_house(peer, id):
		return
	var n := FarmHands.held_crate(peer)
	var rows := in_crate(n)
	var from_truck := rows.is_empty()
	if from_truck:
		for cn: int in crates_parked_at(id):
			rows.append_array(in_crate(cn))
	if rows.is_empty():
		return
	var moved: Array = []
	var wrong := false
	var room := FarmHouses.room(id)
	for a: Dictionary in rows:
		if not FarmHouses.takes(id, String(a.type)):
			wrong = true
			continue
		if moved.size() >= room:
			continue
		moved.append(a)
	if moved.is_empty():
		if wrong:
			FarmExt._say(peer, "The %s is not for birds. They need %s." % [FarmHouses.label(id), FarmHouses.needs_text(String(rows[0].type))])
		else:
			FarmExt._say(peer, "The %s is full (%d of %d)." % [FarmHouses.label(id), FarmHouses.count_in(id), FarmHouses.cap(id)])
		return
	var now := Game.abs_hours()
	for a: Dictionary in moved:
		a["at"] = "house"
		a["house"] = id
		a["next"] = maxf(Game._num(a.get("next"), 0.0), now + 1.0)     # they settle in first
		StoryExt.note("home", String(a.type), 1, peer)
		StoryExt.note("housed", String(a.type), 1, peer)
	Game._add_xp(2 * moved.size())
	Game._mark("animals")
	Game._mark("econ")
	Game._flush()
	if not from_truck and in_crate(n).is_empty() and for_sale.erase(n):
		Game.ext_sync("farm")       # the birds went home again: not for sale any more
	if from_truck:
		FarmHands.refresh_trucks()
	else:
		FarmHands.refresh_crate(peer)
	var rest := rows.size() - moved.size()
	var tip := ""
	if not FarmHouses.content_house(id, now):
		tip = " They need feed and water to lay."
	FarmExt._tell_all("%s let %s out at the %s.%s" % [Net.player_name(peer), herd_text(moved), FarmHouses.label(id), tip])
	if rest > 0:
		FarmExt._say(peer, "%d still in the crate: the %s is full." % [rest, FarmHouses.label(id)])


static func _deliver(peer: int) -> void:
	if not near(peer):
		return
	var all := waiting()
	if all.is_empty():
		FarmExt._say(peer, "None of your animals are waiting here.")
		return
	var pairs := deliverable()
	if pairs.is_empty():
		FarmExt._say(peer, "Delivery needs a house with room. Build %s first (T, Structures)." % FarmHouses.needs_text(String(all[0].type)))
		return
	var rows: Array = []
	for pr: Array in pairs:
		rows.append(pr[0])
	var fee := delivery_fee(rows)
	if Game.wallet < fee:
		FarmExt._say(peer, "Delivery costs %s." % Defs.money(fee))
		return
	Game.wallet -= fee
	for pr: Array in pairs:
		var a: Dictionary = pr[0]
		a["at"] = "deliver"
		a["house"] = String(pr[1])
		a["dd"] = Game.day + 1
	Game._mark("animals")
	Game._mark("econ")
	var rest := all.size() - rows.size()
	FarmExt._tell_all("%s paid %s: Bramble's truck brings %s to the ranch at 6:00 tomorrow morning.%s" % [Net.player_name(peer), Defs.money(fee), herd_text(rows), "" if rest <= 0 else " (%d stay here: no house with room.)" % rest])


## Host, twice a second: deliveries that are due walk into their house; crates that no longer exist anywhere
## (a player left with one in the hands) give their birds back to the market yard.
static func tick(now_day: int, hour: float) -> bool:
	var changed := false
	var came: Array = []
	for a: Dictionary in Game.animals:
		var at := at_of(a)
		if at == "deliver":
			var dd := int(Game._num(a.get("dd"), 0.0))
			if now_day > dd or (now_day == dd and hour >= DELIVER_HOUR):
				a["at"] = "house"
				a.erase("dd")
				if not FarmHouses.exists(String(a.get("house", ""))):
					a["at"] = "market"      # the house was taken down meanwhile: back to the yard
					a["house"] = ""
				else:
					came.append(a)
					StoryExt.note("home", String(a.type), 1, 0)
					StoryExt.note("housed", String(a.type), 1, 0)
				changed = true
	if not came.is_empty():
		FarmExt._tell_all("Bramble's truck was here: %s delivered to the ranch." % herd_text(came))
	var live := FarmHands.items_live()
	var alive := FarmHands.item_crates_alive() if live else FarmHands.old_crates_alive()
	var missing := {}
	for a: Dictionary in Game.animals:
		var at := at_of(a)
		if not at.begins_with("crate:"):
			continue
		var n := at.substr(6).to_int()
		if alive.has(n):
			continue
		# items: a crate must be gone for a few ticks in a row (a load or a late join may still be putting it back)
		missing[n] = int(_gone.get(n, 0)) + 1
		if live and int(missing[n]) < 6:
			continue
		a["at"] = "loose" if a.has("lx") else "market"     # a caught bird runs loose again where it was
		a["house"] = ""
		changed = true
	_gone = missing
	return changed


static var _gone: Dictionary = {}     # host: crate number -> ticks it has not been found


# ------------------------------------------------------------------ selling birds alive (8.4)
## Birds of a house that may go to the market: grown, not "Keeps" (any PC).
static func sellable_at(id: String) -> Array:
	var out: Array = []
	for a: Dictionary in Game.animals:
		if FarmHouses.house_of(a) == id and FarmHouses.is_bird(String(a.type)) and not is_same(a.get("keeps"), true) and not Game.is_baby(a):
			out.append(a)
	return out


## E at a house with an empty (or half full) crate in the hands: up to four of its birds go into the crate.
static func _encrate(peer: int, id: String) -> void:
	if not FarmHouses.exists(id) or not FarmHouses.near_house(peer, id) or FarmHands.holds_bird(peer):
		return
	var n := FarmHands.held_crate(peer)
	if n <= 0 or (not in_crate(n).is_empty() and not for_sale.has(n)):
		return
	var rows := sellable_at(id).slice(0, FarmHands.CRATE_BIRDS - in_crate(n).size())
	if rows.is_empty():
		return
	for a: Dictionary in rows:
		a["at"] = "crate:%d" % n
		a["house"] = ""
	for_sale[n] = true
	Game._mark("animals")
	Game._flush()
	Game.ext_sync("farm")
	FarmHands.refresh_crate(peer)
	FarmExt._say(peer, "%s in the crate. Sell them alive at the market (hold E at the pen), or let them out at a house again." % Game.cap_first(herd_text(rows)))


## What the market pays for the birds in this crate.
static func crate_value(n: int) -> int:
	var total := 0
	for a: Dictionary in in_crate(n):
		total += Game.animal_value(a)
	return total


static func _sell_crate(peer: int) -> void:
	var n := FarmHands.held_crate(peer)
	if n <= 0 or not near(peer) or not for_sale.has(n) or FarmHands.holds_bird(peer):
		return
	var rows := in_crate(n)
	if rows.is_empty():
		return
	var total := crate_value(n)
	for a: Dictionary in rows:
		Game.animals.erase(a)
		StoryExt.note("sold", String(a.type), 1, peer)
	for_sale.erase(n)
	Game.wallet += total
	Game._add_xp(2 * rows.size())
	Game._mark("animals")
	Game._mark("econ")
	Game._flush()
	Game.ext_sync("farm")
	FarmHands.refresh_crate(peer)
	FarmExt._tell_all("%s sold %s alive at the market for %s." % [Net.player_name(peer), herd_text(rows), Defs.money(total)])


static func sale_state() -> Array:
	var out: Array = []
	for n: int in for_sale:
		out.append(n)
	return out


static func apply_sale_state(v: Variant) -> void:
	for_sale = {}
	if v is Array:
		for k: Variant in (v as Array):
			if (k is int or k is float) and int(k) > 0 and int(k) <= MAX_CRATE and for_sale.size() < 64:
				for_sale[int(k)] = true
