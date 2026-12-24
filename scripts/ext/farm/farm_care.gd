class_name FarmCare
extends RefCounted
## Farm seat: looking after the animals of a house. Requests (the host decides, the player must stand there):
##   farm_feed [house id]    one sack of feed into the feed trough (from the hands, a pile near by, the storage)
##   farm_water [house id]   one bucket of water into the water trough
##   farm_nest [house id]    collect every egg that is ready in this house (birds), into the hands
##   farm_keep [animal id, 0 or 1]   the little heart: a "Keeps" animal is never sold or butchered by mistake
## Animals never die of neglect: an empty trough only stops eggs, milk, wool, growing and babies.


static func handle(peer: int, action: String, args: Array) -> bool:
	match action:
		"farm_feed":
			_fill(peer, Game._str_arg(args, 0), true)
		"farm_water":
			_fill(peer, Game._str_arg(args, 0), false)
		"farm_nest":
			_nest(peer, Game._str_arg(args, 0))
		"farm_keep":
			_keep(peer, Game._int_arg(args, 0, 1, 1 << 30), Game._int_arg(args, 1, 0, 1))
		"farm_well":
			_well(peer)
		"farm_sack":
			_sack(peer)
		_:
			return false
	return true


static func _fill(peer: int, id: String, is_feed: bool) -> void:
	if not FarmHouses.exists(id):
		return
	var pos := FarmHouses.feed_pos(id) if is_feed else FarmHouses.water_pos(id)
	if not FarmHouses.in_reach(peer, pos):
		return
	var now := Game.abs_hours()
	var what := "feed" if is_feed else "water"
	var until := FarmHouses.feed_until(id) if is_feed else FarmHouses.water_until(id)
	if until > now + FarmHouses.DAY_H - 0.5:
		FarmExt._say(peer, "The %s trough of the %s is full." % [what, FarmHouses.label(id)])
		return
	if is_feed:
		if not FarmHands.take_feed(peer, pos):
			FarmExt._say(peer, "No feed to hand. Bring a sack of animal feed (Holly's General or the livestock market sell it).")
			return
	elif not FarmHands.take_water(peer):
		FarmExt._say(peer, "Bring a full bucket: draw water at the well (E), then pour it in here.")
		return
	FarmHouses.add_fill(id, is_feed, now)
	Game._add_xp(2)
	var kind := String(FarmHouses.takes_list(id)[0]) if not FarmHouses.takes_list(id).is_empty() else ""
	StoryExt.note("fed" if is_feed else "watered", kind, 1, peer)
	var more := ""
	var left := (FarmHouses.feed_until(id) if is_feed else FarmHouses.water_until(id)) - now
	if left < FarmHouses.DAY_H - 0.5:
		more = " %d animals live here: one more %s makes it a full day." % [FarmHouses.count_in(id), "sack" if is_feed else "bucket"]
	FarmExt._say(peer, "%s trough of the %s: %s.%s" % ["Feed" if is_feed else "Water", FarmHouses.label(id), FarmHouses.level_text(id, is_feed, now), more])
	Game._mark("animals")
	Game._mark("econ")
	if not is_feed:
		Game.ext_sync("farm")


## Eggs that wait in this house: {product: count}.
static func nest_ready(id: String) -> Dictionary:
	var out := {}
	for a: Dictionary in Game.animals:
		if not is_same(a.get("ready"), true) or FarmHouses.house_of(a) != id or not FarmHouses.is_bird(String(a.type)):
			continue
		var prod := String(Defs.animal(String(a.type)).product)
		if prod != "":
			out[prod] = int(out.get(prod, 0)) + clampi(int(Defs.animal(String(a.type)).get("yield", 1)), 1, 20)
	return out


static func nest_count(id: String) -> int:
	var n := 0
	var d := nest_ready(id)
	for k: String in d:
		n += int(d[k])
	return n


static func _nest(peer: int, id: String) -> void:
	if not FarmHouses.exists(id) or not FarmHouses.in_reach(peer, FarmHouses.nest_pos(id)):
		return
	var got := nest_ready(id)
	if got.is_empty():
		FarmExt._say(peer, "The nest boxes are empty. Hens lay when they are fed and watered.")
		return
	var now := Game.abs_hours()
	for a: Dictionary in Game.animals:
		if is_same(a.get("ready"), true) and FarmHouses.house_of(a) == id and FarmHouses.is_bird(String(a.type)):
			var def: Dictionary = Defs.animal(String(a.type))
			if String(def.product) != "":
				a["ready"] = false
				a["next"] = now + float(def.every_h)
	for prod: String in got:
		Game._add_xp(int(got[prod]))
		FarmExt.hand_out(peer, prod, int(got[prod]))
	Game._mark("animals")
	Game._mark("econ")


## What E at the well does for this player: "take" (empty hands: the well's own bucket, full), "fill" (an
## empty bucket in the hands), "" (nothing). Any PC.
static func well_job(peer: int) -> String:
	if not FarmHands.items_live():
		return ""
	var h := ItemsExt.held(peer)
	if h.is_empty() and not Game.carry.has(peer):
		return "take"
	if h.size() >= 3 and String(h[0]) == "bucket" and int(h[2]) == 0:
		return "fill"
	return ""


static func _well(peer: int) -> void:
	if not Spots.has("well") or not FarmHouses.in_reach(peer, Spots.at("well")):
		return
	match well_job(peer):
		"take":
			if not ItemsExt.give(peer, "bucket", 1, 1):
				return
		"fill":
			if not ItemsExt.set_held_data(peer, 1):
				return
		_:
			return
	FarmExt._say(peer, "A bucket of water. Pour it into a water trough (E at the trough).")


## E at the barn storage with empty hands: one sack of animal feed out of the storage.
static func _sack(peer: int) -> void:
	if not Spots.has("parking") or not FarmHouses.in_reach(peer, Spots.at("parking"), 9.0):
		return
	if not FarmHands.items_live() or not FarmHands.hands_free(peer):
		return
	if int(Game.inventory.get("feed", 0)) <= 0:
		FarmExt._say(peer, "No animal feed in the storage. Holly's General and the livestock market sell it.")
		return
	if ItemsExt.take_stored(peer, "feed", 1):
		FarmExt._say(peer, "A sack of animal feed (%d left in the storage). Tip it into a feed trough (E at the trough)." % int(Game.inventory.get("feed", 0)))


static func _keep(peer: int, id: int, on: int) -> void:
	if id < 1 or on < 0:
		return
	for a: Dictionary in Game.animals:
		if int(a.get("id", 0)) == id:
			var home := FarmHouses.house_of(a)
			if home == "" or not FarmHouses.near_house(peer, home, 6.0):
				return
			a["keeps"] = on == 1
			FarmExt._say(peer, "%s %s" % [Game.cap_first(Game.animal_label(a)), "stays for good: never sold or butchered by mistake." if on == 1 else "may be sold again."])
			Game._mark("animals")
			return
