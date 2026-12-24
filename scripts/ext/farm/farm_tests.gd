class_name FarmTests
extends RefCounted
## Farm seat: rule checks for the animals of the full version (run by FarmExt.selftest in the unit tests).
## A list of failure texts, empty = all good. Everything it touches is put back.


static func run() -> Array:
	var fails: Array = []
	var keep := {
		"animals": Game.animals.duplicate(true), "troughs": Game.troughs.duplicate(true), "inv": Game.inventory.duplicate(true),
		"wallet": Game.wallet, "xp": Game.xp, "carry": Game.carry.duplicate(true), "goods": Game.goods.duplicate(true),
		"sites": BuildExt.sites.duplicate(true), "next_site": BuildExt.next_site, "water": FarmHouses.water.duplicate(true),
		"pump": FarmHouses.pump.duplicate(true), "crate": FarmMarket.next_crate, "dirty": Game._dirty.duplicate(true),
		"day": Game.day, "minutes": Game.minutes, "next_id": Game.next_animal_id,
		"packs": Game.backpacks.duplicate(true),
	}
	var was_quiet := FarmExt._quiet
	var items_keep := ItemsExt.state()
	var items_pos: Dictionary = ItemsExt._test_pos.duplicate()
	FarmExt._quiet = true
	_run(fails)
	ItemsExt.apply_state(items_keep)
	ItemsExt._test_pos = items_pos
	FarmExt._quiet = was_quiet
	FarmHouses._test_pos = {}
	Game.animals = keep.animals
	Game.troughs = keep.troughs
	Game.inventory = keep.inv
	Game.wallet = keep.wallet
	Game.xp = keep.xp
	Game.carry = keep.carry
	Game.goods = keep.goods
	BuildExt.sites = keep.sites
	BuildExt.next_site = keep.next_site
	FarmHouses.water = keep.water
	FarmHouses.pump = keep.pump
	FarmMarket.next_crate = keep.crate
	Game._dirty = keep.dirty
	Game.day = keep.day
	Game.minutes = keep.minutes
	Game.next_animal_id = keep.next_id
	Game.backpacks = keep.packs
	return fails


static func _site(id: int, tid: String, rot: int, done: bool) -> Dictionary:
	var d: Dictionary = BuildDefs.STRUCTS[tid]
	var s := {"id": id, "t": tid, "gx": 3000 + 40 * id, "gz": 3000, "r": rot, "w": int(d.work) if done else int(d.work) - 1, "wood": int(d.wood), "stone": int(d.stone)}
	BuildExt.sites.append(s)
	return s


## How many of a small kind are in a player's pockets / backpack (items seat words).
static func _pocket(peer: int, kind: String) -> int:
	var n := 0
	for b: Variant in Game.backpack_items(peer):
		var bb := ItemsDefs.from_carry(String(b))
		if bb.size() >= 2 and String(bb[0]) == kind:
			n += int(bb[1])
	return n


static func _stand(peer: int, at: Vector3) -> void:
	FarmHouses._test_pos[peer] = at
	ItemsExt._test_pos[peer] = at       # the items seat asks where the player stands too


static func _run(fails: Array) -> void:
	FarmHands.register()       # the crate and the caught bird are things of the items seat (as in a built world)
	var me := 77
	Game.backpacks[me] = {"cap": 6, "items": []}     # the pockets every player has (small things go there first)
	Game.animals = []
	Game.carry = {}
	Game.goods = {}
	Game.wallet = 1000000
	Game.inventory = {"feed": 3}
	BuildExt.sites = []
	FarmHouses.water = {}
	FarmHouses.pump = {}
	FarmMarket.next_crate = 1
	# --- houses: a finished structure is a house, an unfinished one is not
	_site(901, "hen_house", 1, true)
	_site(902, "pig_house", 0, true)
	_site(903, "hen_house", 2, false)
	FarmHouses.tidy()
	var hen := "s901"
	var pig := "s902"
	if not FarmHouses.exists(hen) or not FarmHouses.exists(pig) or FarmHouses.exists("s903") or FarmHouses.exists("s9") or FarmHouses.exists("nonsense"):
		fails.append("houses: only finished animal houses (and the map's pens) are houses")
	if FarmHouses.cap(hen) != 12 or FarmHouses.cap(pig) != 6 or not FarmHouses.takes(hen, "chicken") or not FarmHouses.takes(hen, "duck") or FarmHouses.takes(hen, "pig") or not FarmHouses.takes(pig, "pig") or FarmHouses.takes(pig, "cow"):
		fails.append("houses: who lives where is wrong")
	for id: String in [hen, pig]:
		var site := BuildRules.site_rect(FarmHouses.site_of(id))
		var y := FarmHouses.yard(id)
		if not site.encloses(y) or y.size.x < 4.0 or y.size.y < 4.0:
			fails.append("houses: the yard of %s is not inside its outline (%s in %s)" % [id, str(y), str(site)])
		for pos: Vector3 in [FarmHouses.feed_pos(id), FarmHouses.water_pos(id), FarmHouses.nest_pos(id), FarmHouses.gate_pos(id)]:
			if not site.grow(0.01).has_point(Vector2(pos.x, pos.z)):
				fails.append("houses: a trough, nest box or gate of %s is outside its outline" % id)
		var eat: Array = FarmHouses.eat_spot(id)
		if not y.grow(0.6).has_point(Vector2((eat[0] as Vector3).x + (eat[1] as Vector3).x, (eat[0] as Vector3).z + (eat[1] as Vector3).z)):
			fails.append("houses: the animals of %s cannot reach their feed trough" % id)
	if FarmHouses.fed(hen, 5.0) or FarmHouses.watered(hen, 5.0) or not Game.pen_ids().has(hen):
		fails.append("houses: a new house does not start with empty troughs")
	for tid: String in FarmHouses.BUILT:
		if not BuildDefs.STRUCTS.has(tid) or BuildDefs.struct_index(tid) < 8 or FarmHouseParts.solids(tid).size() < 8 or BuildStructs.parts(tid).size() < (FarmHouseParts.ART_STEPS if FarmHouseParts.art_ok(tid) else 40) or BuildStructs.frame_count(tid) <= 0:
			fails.append("houses: %s is not a complete staged structure" % tid)
	# --- buying: the animal waits at the market, wherever there is room or not
	var w0: int = Game.wallet
	for i in 5:
		Game._handle(me, "buy_animal", ["chicken"])
	Game._handle(me, "buy_animal", ["pig"])
	if Game.animals.size() != 6 or FarmMarket.waiting().size() != 6 or FarmMarket.waiting(true).size() != 5 or Game.wallet != w0 - 5 * int(Defs.animal("chicken").buy) - int(Defs.animal("pig").buy):
		fails.append("market: bought animals do not wait at the market")
	if FarmHouses.count_in(hen) != 0 or FarmHouses.house_of(Game.animals[0]) != "":
		fails.append("market: a waiting animal already counts as housed")
	# --- the crate: only at the yard, four birds, never thrown away with birds in it
	_stand(me, FarmMarket.yard_center() + Vector3(60, 0, 0))
	Game._handle(me, "farm_crate", [])
	if not Game.carry.is_empty():
		fails.append("crate: handed out far away from the market yard")
	_stand(me, FarmMarket.yard_center())
	Game._handle(me, "farm_crate", [])
	var n := FarmHands.held_crate(me)
	if n <= 0 or FarmMarket.in_crate(n).size() != 4 or FarmMarket.waiting(true).size() != 1:
		fails.append("crate: E at the yard does not put four birds in a crate (%s)" % str(Game.carry))
	Game._handle(me, "farm_crate", [])
	if FarmMarket.in_crate(n).size() != 4:
		fails.append("crate: a fifth bird went into a full crate")
	# (with the items seat a crate is a thing like any other: X sets it down, birds and all - only the storage and
	# the backpack refuse it)
	for word: String in (["store_carry", "stash"] if FarmHands.items_live() else ["drop_carry", "store_carry", "stash"]):
		Game._handle(me, word, [])
	if FarmHands.held_crate(me) != n or int(Game.inventory.get("poultry_crate", 0)) != 0:
		fails.append("crate: a crate with birds could be thrown away, stored or stashed")
	for bad: Array in [[], [7], ["s903"], ["moon"], [pig], [null]]:
		Game._handle(me, "farm_uncrate", bad)
	if FarmMarket.in_crate(n).size() != 4:
		fails.append("crate: birds got out at a wrong place")
	_stand(me, FarmHouses.center(pig))
	Game._handle(me, "farm_uncrate", [pig])
	_stand(me, FarmHouses.center(hen) + Vector3(80, 0, 0))
	Game._handle(me, "farm_uncrate", [hen])
	if FarmMarket.in_crate(n).size() != 4 or FarmHouses.count_in(pig) != 0:
		fails.append("crate: birds got into the pig house, or out from far away")
	_stand(me, FarmHouses.center(hen))
	Game._handle(me, "farm_uncrate", [hen])
	if FarmHouses.count_in(hen) != 4 or not FarmMarket.in_crate(n).is_empty() or FarmHands.held_crate(me) != n:
		fails.append("crate: the birds are not let out at the chicken house (or the empty crate is gone)")
	for a: Dictionary in Game.animals:
		if FarmHouses.house_of(a) == hen and (String(a.house) != hen or String(a.at) != "house"):
			fails.append("crate: a housed bird does not remember its house")
	Game._handle(me, "drop_carry", [])
	if FarmHands.held_crate(me) != 0:
		fails.append("crate: an empty crate cannot be put down")
	Game.carry.erase(me)
	# --- a crate on a pickup parked at the house is unloaded from there
	_stand(me, FarmMarket.yard_center())
	Game._handle(me, "farm_crate", [])
	var n2 := FarmHands.held_crate(me)
	Game.vehicles.append({"name": "VT1", "type": "bramble", "color": "#c0392b", "x": FarmHouses.center(hen).x + 9.0, "y": 0.0, "z": FarmHouses.center(hen).z, "yaw": 0.0, "fuel": 1.0})
	if FarmHands.items_live():
		Game._handle(me, "items_load", ["VT1"])     # the items seat: the crate goes into a slot of the bed
	else:
		Game.goods["VT1"] = [String(Game.carry.get(me, ""))]
	Game.carry.erase(me)
	if n2 <= 0 or not FarmMarket.crates_parked_at(hen).has(n2) or not FarmMarket.crates_parked_at(pig).is_empty():
		fails.append("crate: a crate on a pickup by the house is not found (or is found from far away)")
	_stand(me, FarmHouses.center(hen))
	Game._handle(me, "farm_uncrate", [hen])
	if FarmHouses.count_in(hen) != 5 or not FarmHands.crates_in("VT1").has(n2):
		fails.append("crate: the pickup is not unloaded into the house")
	# a crate nobody has any more gives its birds back to the market
	Game._handle(me, "buy_animal", ["duck"])
	var lost: Dictionary = Game.animals[-1]
	lost["at"] = "crate:555"
	for i in 6:          # (with the items seat a crate must be missing for a few ticks in a row)
		FarmMarket.tick(Game.day, 12.0)
	if String(lost.at) != "market":
		fails.append("crate: birds of a lost crate do not come back to the market yard")
	Game.goods.erase("VT1")
	Game.vehicles.pop_back()
	# --- a loose bird: caught with E, set down with X, let go in a coop
	var lid := FarmExt.add_loose("chicken", "Pepper!!", Vector3(500, 0, 500))
	var loose := FarmExt.animal(lid)
	if lid <= 0 or String(loose.get("at", "")) != "loose" or String(loose.get("name", "")) != "Pepper" or not is_same(loose.get("keeps"), true) or FarmHouses.house_of(loose) != "" or FarmExt.place_of(loose).is_empty():
		fails.append("loose: a loose hen is not put out as a named keeper without a house")
	_stand(me, Vector3(560, 0, 500))
	Game._handle(me, "farm_catch", [lid])
	for bad: Array in [[], ["x"], [-1], [424242]]:
		Game._handle(me, "farm_catch", bad)
	if String(loose.at) != "loose" or Game.carry.has(me):
		fails.append("loose: caught from far away, or by a bad request")
	_stand(me, Vector3(501, 0, 500))
	Game._handle(me, "farm_catch", [lid])
	if not FarmHands.holds_bird(me) or FarmMarket.in_crate(FarmHands.held_crate(me)).size() != 1 or not FarmExt.place_of(loose).is_empty():
		fails.append("loose: E does not put the hen in my arms")
	Game._handle(me, "stash", [])
	Game._handle(me, "store_carry", [])
	_stand(me, Vector3(520, 0, 510))
	Game._handle(me, "drop_carry", [])
	if Game.carry.has(me) or String(loose.at) != "loose" or absf(float(loose.lx) - 520.0) > 0.2 or absf(float(loose.lz) - 510.0) > 0.2:
		fails.append("loose: X does not set the hen down where I stand")
	Game._handle(me, "farm_catch", [lid])
	_stand(me, FarmMarket.yard_center())
	Game._handle(me, "farm_crate", [])
	Game._handle(me, "farm_back", [])
	if not FarmHands.holds_bird(me) or FarmMarket.in_crate(FarmHands.held_crate(me)).size() != 1:
		fails.append("loose: a carried hen got mixed up with the market's crates")
	_stand(me, FarmHouses.center(hen))
	Game._handle(me, "farm_uncrate", [hen])
	if Game.carry.has(me) or FarmHouses.house_of(loose) != hen or FarmHouses.count_in(hen) != 6:
		fails.append("loose: the caught hen is not let go in the chicken house")
	Game.animals.erase(loose)
	# --- feed and water: both are needed, nothing else happens without them
	var now := Game.abs_hours()
	var layer: Dictionary = {}
	for a: Dictionary in Game.animals:
		if FarmHouses.house_of(a) == hen:
			a["next"] = now - 1.0
			a["ready"] = false
			layer = a
	Game._host_tick(0.1)
	if is_same(layer.get("ready"), true):
		fails.append("care: a hen laid without feed and water")
	# items seat built: feed is a sack in the hands, water a full bucket (far from the barn the storage does not count)
	var live := FarmHands.items_live()
	_stand(me, FarmHouses.feed_pos(hen) + Vector3(40, 0, 0))
	if live:
		Game.carry[me] = ItemsDefs.to_carry("feed", 2, 0)
		Game._handle(me, "farm_feed", [hen])
		if not FarmHouses.fed(hen, now):
			_stand(me, FarmHouses.feed_pos(hen))
			Game.carry.erase(me)
			Game._handle(me, "farm_feed", [hen])
			if FarmHouses.fed(hen, now):
				fails.append("care: the trough was filled with no feed in the hands, far from the barn")
			Game.carry[me] = ItemsDefs.to_carry("feed", 2, 0)
		else:
			fails.append("care: the trough was filled from far away")
	else:
		Game._handle(me, "farm_feed", [hen])
		if FarmHouses.fed(hen, now):
			fails.append("care: the trough was filled from far away")
	_stand(me, FarmHouses.feed_pos(hen))
	Game._handle(me, "farm_feed", [hen])
	if not FarmHouses.fed(hen, now) or (int(Game.inventory.get("feed", 0)) != 2 if not live else ItemsExt.held(me) != ["feed", 1, 0]):
		fails.append("care: one sack does not fill the feed trough (%s)" % str(ItemsExt.held(me)))
	Game._handle(me, "farm_feed", [hen])
	if (int(Game.inventory.get("feed", 0)) != 2 if not live else ItemsExt.held(me) != ["feed", 1, 0]):
		fails.append("care: a full trough took another sack")
	Game.carry.erase(me)
	Game._host_tick(0.1)
	if is_same(layer.get("ready"), true):
		fails.append("care: a hen laid with feed but no water")
	_stand(me, FarmHouses.water_pos(hen))
	if live:
		Game._handle(me, "farm_water", [hen])
		if FarmHouses.watered(hen, now):
			fails.append("care: the water trough was filled without a bucket of water")
		Game.carry[me] = ItemsDefs.to_carry("bucket", 1, 1)
	Game._handle(me, "farm_water", [hen])
	if live and ItemsExt.held(me) != ["bucket", 1, 0]:
		fails.append("care: pouring the bucket does not leave the empty bucket in the hands (%s)" % str(ItemsExt.held(me)))
	if live:
		# the well: an empty bucket is filled, empty hands get the well's bucket, a milk bucket is not touched
		_stand(me, Spots.at("well"))
		Game._handle(me, "farm_well", [])
		Game.carry.erase(me)
		Game._handle(me, "farm_well", [])
		var full := ItemsExt.held(me) == ["bucket", 1, 1]
		Game.carry[me] = ItemsDefs.to_carry("bucket", 1, 2)
		Game._handle(me, "farm_well", [])
		if not full or ItemsExt.held(me) != ["bucket", 1, 2]:
			fails.append("well: buckets of water are not handed out right")
		Game.carry.erase(me)
		_stand(me, Spots.at("well") + Vector3(50, 0, 0))
		Game._handle(me, "farm_well", [])
		if not ItemsExt.held(me).is_empty():
			fails.append("well: water was drawn from far away")
		Game.carry.erase(me)
	Game._host_tick(0.1)
	if not FarmHouses.content_house(hen, now) or not is_same(layer.get("ready"), true):
		fails.append("care: fed and watered hens do not lay")
	if absf(FarmHouses.feed_until(hen) - (now + 24.0)) > 0.01 or FarmHouses.level(hen, true, now) != 2 or FarmHouses.level(hen, true, now + 30.0) != 0:
		fails.append("care: one sack does not last five hens a day")
	# twelve animals need two sacks for a day
	Game.troughs[hen] = 0.0
	var extra: Array = []
	while FarmHouses.count_in(hen) < 12:
		var e: Dictionary = Game._add_animal("chicken")
		e["house"] = hen
		extra.append(e)
	if FarmHouses.room(hen) != 0 or FarmHouses.fills_needed(hen) != 2 or absf(FarmHouses.fill_hours(hen) - 12.0) > 0.01:
		fails.append("care: a full house does not need two sacks")
	FarmHouses.add_fill(hen, true, now)
	FarmHouses.add_fill(hen, true, now)
	if absf(FarmHouses.feed_until(hen) - (now + 24.0)) > 0.01 or FarmHouses.add_fill(hen, true, now):
		fails.append("care: two sacks do not fill a full house for exactly a day")
	_stand(me, FarmMarket.yard_center())
	Game._handle(me, "farm_crate", [])
	_stand(me, FarmHouses.center(hen))
	Game._handle(me, "farm_uncrate", [hen])
	if FarmHouses.count_in(hen) != 12:
		fails.append("houses: a thirteenth bird got into a house for twelve")
	_stand(me, FarmMarket.yard_center())
	Game._handle(me, "farm_back", [])
	Game._handle(me, "drop_carry", [])
	for e: Dictionary in extra:
		Game.animals.erase(e)
	# --- eggs at the nest box go into the hands
	for a: Dictionary in Game.animals:
		if FarmHouses.house_of(a) == hen:
			a["ready"] = true
	var ready := FarmCare.nest_count(hen)
	Game.carry.erase(me)
	_stand(me, FarmHouses.nest_pos(hen))
	Game._handle(me, "farm_nest", [hen])
	var g := Defs.parse_goods(String(Game.carry.get(me, "")))
	var got := int(Game.inventory.get("egg", 0)) + (int(g[1]) if String(g[0]) == "egg" else 0) + (int(ItemsExt.held(me)[1]) if ItemsExt.held(me).size() > 1 else 0) + _pocket(me, "egg")
	if ready != 5 or got != 5 or FarmCare.nest_count(hen) != 0:
		fails.append("care: the nest box does not hand out every egg once (%d ready, %d got)" % [ready, got])
	Game._handle(me, "farm_nest", [hen])
	g = Defs.parse_goods(String(Game.carry.get(me, "")))
	if int(Game.inventory.get("egg", 0)) + (int(g[1]) if String(g[0]) == "egg" else 0) + _pocket(me, "egg") > 5:
		fails.append("care: eggs could be collected twice")
	Game.carry.erase(me)
	# --- the heart: a keeper is not sold and not butchered; meat only from grown animals
	var hog: Dictionary = Game._add_animal("pig")
	hog["house"] = pig
	if not FarmExt.take_for_meat(int(hog.id)).is_empty() or FarmExt.meat_reason(int(hog.id)) == "":
		fails.append("meat: a pig that is not grown could be taken")
	hog["grown"] = true
	_stand(me, FarmHouses.center(pig) + Vector3(70, 0, 0))
	Game._handle(me, "farm_keep", [int(hog.id), 1])
	if is_same(hog.get("keeps"), true):
		fails.append("keeps: the heart was set from far away")
	_stand(me, FarmHouses.center(pig))
	Game._handle(me, "farm_keep", [int(hog.id), 1])
	Game._handle(me, "sell_grown", [])
	if not is_same(hog.get("keeps"), true) or not Game.animals.has(hog) or not FarmExt.take_for_meat(int(hog.id)).is_empty() or FarmExt.meat_reason(int(hog.id)) == "":
		fails.append("keeps: a keeper was sold or taken for meat")
	for bad: Array in [[], ["x", 1], [int(hog.id), 2], [int(hog.id), -1], [-4, 1], [999999, 1]]:
		Game._handle(me, "farm_keep", bad)
	if not is_same(hog.get("keeps"), true):
		fails.append("keeps: a bad request changed the heart")
	Game._handle(me, "farm_keep", [int(hog.id), 0])
	if FarmExt.meat_reason(int(hog.id)) != "" or FarmExt.unsite_reason(902) == "":
		fails.append("keeps: a grown pig without the heart cannot be taken, or its house can be torn down under it")
	var taken := FarmExt.take_for_meat(int(hog.id))
	if String(taken.get("type", "")) != "pig" or Game.animals.has(hog) or FarmExt.unsite_reason(902) != "":
		fails.append("meat: taking a grown pig does not hand over its row and remove it")
	# the money rule (8.3): a bought animal butchered at once loses money; a raised one pays more as meat than alive
	for type: String in Defs.FULL_ANIMALS:
		var row: Dictionary = Defs.FULL_ANIMALS[type]
		var meat := Defs.full_butcher_value(row)
		if meat <= 0:
			continue
		if row.has("grow_days"):
			if not (int(row.buy) < int(row.sell_grown) and int(row.sell_grown) < meat):
				fails.append("money: a raised %s must pay buy < alive < butchered" % type)
		elif meat >= int(row.buy):
			fails.append("money: buying %s and butchering at once makes money" % Defs.an(type))
	# --- the lead rope (8.2, 8.4): market -> rope -> house; only the right house; X lets go; selling alive pays its
	# value, a keeper is refused; bad requests change nothing
	var pg: Dictionary = Game._add_animal("pig")
	pg["at"] = "market"
	pg["house"] = ""
	var cw: Dictionary = Game._add_animal("cow")
	cw["at"] = "market"
	cw["house"] = ""
	var hn: Dictionary = Game._add_animal("chicken")
	hn["at"] = "market"
	hn["house"] = ""
	var mc := FarmMarket.yard_center()
	for a: Dictionary in [pg, cw, hn]:
		FarmLead._test_at[int(a.id)] = mc
	Game.carry.erase(me)
	_stand(me, mc + Vector3(30, 0, 0))
	Game._handle(me, "farm_lead", [int(pg.id)])
	if String(pg.at) != "market":
		fails.append("lead: a pig was put on the rope from far away")
	_stand(me, mc)
	for bad: Array in [[], ["x"], [-3], [999999], [int(hn.id)]]:
		Game._handle(me, "farm_lead", bad)
	if String(hn.at) != "market" or not FarmLead.led_by(me).is_empty():
		fails.append("lead: a hen or a bad request went on the rope")
	Game._handle(me, "farm_lead", [int(pg.id)])
	Game._handle(me, "farm_lead", [int(cw.id)])
	if FarmLead.led_by(me).size() != 2 or String(pg.at) != "lead:%d" % me or FarmHouses.house_of(pg) != "":
		fails.append("lead: the pig and the cow are not on my rope")
	_stand(me, FarmHouses.center(pig))
	Game._handle(me, "farm_unlead", [hen])
	Game._handle(me, "farm_unlead", [pig])
	if FarmHouses.house_of(pg) != pig or String(cw.at) != "lead:%d" % me:
		fails.append("lead: the pig did not walk into the pig house, or the cow went in with it")
	FarmLead._test_at[int(cw.id)] = FarmHouses.center(pig) + Vector3(1, 0, 0)
	Game._handle(me, "farm_letgo", [])
	if String(cw.at) != "loose" or not FarmLead.led_by(me).is_empty():
		fails.append("lead: X does not let go of the rope")
	_stand(me, FarmHouses.center(pig) + Vector3(1, 0, 0))
	Game._handle(me, "farm_lead", [int(cw.id)])
	cw["keeps"] = true
	_stand(me, mc)
	w0 = Game.wallet
	Game._handle(me, "farm_sell", [])
	if not Game.animals.has(cw) or Game.wallet != w0:
		fails.append("lead: a keeper was sold alive")
	cw["keeps"] = false
	var val := FarmLead.price(cw)
	Game._handle(me, "farm_sell", [])
	if Game.animals.has(cw) or Game.wallet != w0 + val or val <= 0:
		fails.append("lead: selling the cow alive at the market does not pay %d" % val)
	Game.animals.erase(hn)
	Game.animals.erase(pg)
	FarmLead._test_at = {}
	# the stock rack: a pickup takes animals only with one; it costs $120 once; it survives the state trip
	var keep_racks := FarmLead.racks.duplicate()
	FarmLead.racks = {}
	Game.vehicles.append({"name": "VT9", "type": "bramble", "color": "#c0392b", "x": mc.x + 3.0, "y": 0.0, "z": mc.z, "yaw": 0.0, "fuel": 1.0})
	var no_rack := FarmLead.room_of("VT9")
	_stand(me, mc)
	w0 = Game.wallet
	Game._handle(me, "farm_rack", ["VT9"])
	Game._handle(me, "farm_rack", ["VT9"])
	var rk: Variant = JSON.parse_string(JSON.stringify(FarmLead.state()))
	FarmLead.apply_state(rk)
	if int(no_rack[0]) != 0 or int(FarmLead.room_of("VT9")[0]) != 2 or Game.wallet != w0 - FarmLead.RACK_PRICE or not FarmLead.racks.has("VT9"):
		fails.append("rack: a pickup takes animals without a rack, or the rack is not paid once and kept")
	FarmLead.apply_state([7, "x".repeat(40), null])
	if not FarmLead.racks.is_empty():
		fails.append("rack: rubbish rack names are accepted")
	Game.vehicles.pop_back()
	FarmLead.racks = keep_racks
	# --- birds sold alive (8.4): an empty crate filled at their house, hold E at the market pays their value
	var sale_keep := FarmMarket.for_sale.duplicate()
	Game.carry[me] = ItemsDefs.to_carry("poultry_crate", 1, 77) if FarmHands.items_live() else "goods:poultry_crate:77"
	var sellable := FarmMarket.sellable_at(hen).size()
	_stand(me, FarmHouses.center(hen))
	Game._handle(me, "farm_encrate", [hen])
	var in77 := FarmMarket.in_crate(77).size()
	_stand(me, FarmMarket.yard_center())
	Game._handle(me, "farm_back", [])
	var w1: int = Game.wallet
	var val77 := FarmMarket.crate_value(77)
	Game._handle(me, "farm_sellcrate", [])
	if sellable < 1 or in77 != mini(4, sellable) or val77 <= 0 or Game.wallet != w1 + val77 or not FarmMarket.in_crate(77).is_empty() or FarmMarket.for_sale.has(77):
		fails.append("sale: birds from home are not crated and sold alive at the market (%d could go, %d crated)" % [sellable, in77])
	Game.carry.erase(me)
	FarmMarket.for_sale = sale_keep
	# --- delivery: needs a house with room, costs the fee, arrives at 6:00 the next morning
	Game.animals = Game.animals.filter(func(a: Dictionary) -> bool: return String(a.get("at", "house")) == "house")
	Game._handle(me, "buy_animal", ["turkey"])
	Game._handle(me, "buy_animal", ["cow"])
	var keep_pens: Array = Game.animals.duplicate()
	_stand(me, FarmMarket.yard_center())
	var pairs := FarmMarket.deliverable()
	w0 = Game.wallet
	Game._handle(me, "farm_deliver", [])
	var sent := 0
	for a: Dictionary in Game.animals:
		if String(a.get("at", "")) == "deliver":
			sent += 1
	if sent != pairs.size() or sent < 1 or Game.wallet >= w0:
		fails.append("delivery: animals with a house are not sent for the fee (%d of %d)" % [sent, pairs.size()])
	FarmMarket.tick(Game.day, 23.0)
	FarmMarket.tick(Game.day + 1, 5.9)
	var early := 0
	for a: Dictionary in Game.animals:
		if String(a.get("at", "")) == "deliver":
			early += 1
	FarmMarket.tick(Game.day + 1, 6.1)
	var late := 0
	for a: Dictionary in Game.animals:
		if String(a.get("at", "")) == "deliver":
			late += 1
	if early != sent or late != 0:
		fails.append("delivery: not at 6:00 the next morning (%d waiting before, %d after)" % [early, late])
	if keep_pens.is_empty():
		fails.append("delivery: nothing to deliver")
	# --- babies are born into their parents' house
	Game.animals = []
	var h1: Dictionary = Game._add_animal("chicken")
	var h2: Dictionary = Game._add_animal("chicken")
	for a: Dictionary in [h1, h2]:
		a["house"] = hen
		a["pet"] = Game.day
	Game.troughs[hen] = now + 500.0
	FarmHouses.water[hen] = 0.0
	if Game._breed_tick(1.0, now, 0.0):
		fails.append("babies: hens without water pair up")
	FarmHouses.water[hen] = now + 500.0
	Game._breed_tick(1.0, now, 0.0)
	var mother: Dictionary = h1 if Game.is_expecting(h1) else h2
	if not Game.is_expecting(mother):
		fails.append("babies: two happy hens in a built house do not pair up")
	else:
		Game._breed_tick(0.1, now + Game.BREED_HOURS + 1.0, 0.99)
		var chick: Dictionary = Game.animals[-1]
		if Game.animals.size() != 3 or String(chick.get("house", "")) != hen or FarmHouses.house_of(chick) != hen or not is_same(chick.get("keeps"), true):
			fails.append("babies: a chick is not born into its mother's house as a named keeper")
	# --- rows from a save or the host: junk is cleaned, old rows are at home
	var rows: Array = Game._clean_animals([{"id": 5, "type": "chicken"}, {"id": 6, "type": "chicken", "house": 12, "keeps": "yes", "at": ["x"]},
		{"id": 7, "type": "chicken", "house": "s901", "keeps": true, "at": "crate:12"}, {"id": 8, "type": "pig", "at": "deliver", "dd": 4, "house": "s902"},
		{"id": 9, "type": "pig", "at": "crate:"}, {"id": 10, "type": "pig", "at": "somewhere-else-entirely"}])
	if rows.size() != 6 or String(rows[0].at) != "house" or String(rows[0].house) != "" or rows[0].keeps or String(rows[1].house) != "" or rows[1].keeps or String(rows[1].at) != "house" \
			or String(rows[2].at) != "crate:12" or not rows[2].keeps or String(rows[3].at) != "deliver" or int(rows[3].dd) != 4 or String(rows[4].at) != "house" or String(rows[5].at) != "house":
		fails.append("rows: farm fields from a save are not cleaned")
	if FarmHouses.house_of(rows[0]) != Game.pen_of("chicken"):
		fails.append("rows: an old row is not at home in the pen of its kind")
	# --- the state round trip (late joiner, save file)
	FarmHouses.water = {hen: 123.456, "s77777": 5.0}
	FarmHouses.pump = {pig: true}
	FarmMarket.next_crate = 41
	var st := FarmExt.state()
	var back: Variant = JSON.parse_string(JSON.stringify(st))
	FarmHouses.apply_state((back as Dictionary).get("h", {}))
	if absf(float(FarmHouses.water.get(hen, 0.0)) - 123.46) > 0.011 or FarmHouses.water.has("s77777") or not FarmHouses.pump.has(pig) or FarmHouses.water_until(pig) != INF or int((back as Dictionary).get("c", 0)) != 41:
		fails.append("state: water, pumps and the crate counter do not survive the trip")
	FarmHouses.apply_state({"w": {"s1": "wet", 7: 3.0, "s2": INF}, "p": [4, "s3"]})
	if FarmHouses.water.has("s1") or FarmHouses.water.has("s2") or FarmHouses.water.size() != 0 or not FarmHouses.pump.has("s3") or FarmHouses.pump.size() != 1:
		fails.append("state: rubbish water numbers are accepted")
	if var_to_bytes(st).size() > 2000:
		fails.append("state: the farm state is too big")
