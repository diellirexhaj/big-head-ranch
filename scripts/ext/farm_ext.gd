class_name FarmExt
extends RefCounted
## Feature seat "farm": the ranch's animals (full version, package 4) and the hands-on farming minigames
## (milking a cow by hand, first-person seed planting).
## ANIMALS (docs/full/GAME_DESIGN.md, section 8) - the real work is in scripts/ext/farm/:
##   farm_houses.gd      - animal houses: built and placed by the players (staged structures of the build seat),
##                         plus the pens the map still has; feed and water per house; who lives where
##   farm_house_parts.gd - what a house looks like (boxes in building order, collision, where the troughs are)
##   farm_market.gd      - Bramble Livestock Market: bought animals wait there; poultry crate; delivery
##   farm_care.gd        - feed, water, collect eggs at the nest box, the "Keeps" heart
##   farm_hands.gd       - the one place where the farm meets the items seat (crate, products, feed, bucket)
##   farm_yard.gd        - the node in the world: market yard, troughs, nest boxes, gates, prompts, the host's tick
##   farm_card.gd        - the status card of the animal you look at
## Requests: farm_crate / farm_back / farm_uncrate [house] / farm_deliver / farm_feed [house] / farm_water [house] /
## farm_nest [house] / farm_keep [animal, 0|1]. What other seats may call: FarmExt.take_for_meat(id),
## FarmExt.animal(id), FarmHouses.* (read only).
## MINIGAMES - in scripts/ext/farm/ too:
##   farm_ctl.gd   - one node in the world: takes over E at a ready cow / a prepared plot (tap = by hand,
##                   hold = the old quick way), starts and ends the minigames, draws stool and bucket for friends
##   farm_milk.gd  - milking by hand (stool, close view, two hands, bucket)
##   farm_plant.gd - planting in first person (seed packet, dibber holes, seeds, soil, watering can)
## THE HOST DECIDES everything that counts. Only three kinds of message travel:
##   farm_milk_start [cow id] / farm_plant_start [plot]   -> a claim (one player per cow / plot, one job per player)
##   farm_milk_done [cow id, quality 0..100, kicks] / farm_plant_done [plot, seed, care 0..100]
##   farm_stop []                                          -> give the claim back
## The plain E way (Game "collect" / "plant" / "water") is untouched: bots and the flow test use it.

## false = the game behaves exactly as if this feature did not exist. Set true when it works.
const ON := true

const MILKABLE: Array[String] = ["cow"]
const MILK_BONUS_MAX := 1          # extra bottles for a calm, clean milking (never more)
const MILK_GOOD_QUALITY := 75      # quality needed for the bonus
const MILK_MIN_SEC := 5.0          # nobody fills a bucket faster than this: no bonus below it
const PLANT_HEAD_MAX := 0.25       # careful planting: head start of at most a quarter of the first growth stage
const PLANT_MIN_SEC := 6.0
const CLAIM_MAX_SEC := 150.0       # a forgotten claim is given back by the host after this long
const MAX_CLAIMS := 16
const PLANT_ON := false            # planting by hand is offered to the player (the host rules are always there)

static var milk: Dictionary = {}    # cow id (int) -> peer (int)
static var plant: Dictionary = {}   # plot index (int) -> peer (int)
static var _t0: Dictionary = {}     # host only: "m12" / "p7" -> msec when the claim started
static var _test_age := -1.0        # selftest only: pretend every claim is this many seconds old
static var _quiet := false          # selftest only: no toasts


static func flat_rects() -> Array:
	return []


static func roads() -> Array:
	return []


static func places() -> Array:
	return []


static func height_offset(_x: float, _z: float) -> float:
	return 0.0


## Build the place. Called once per world, after the base map. root is the World node.
static func build(root: Node3D) -> void:
	if root.get_node_or_null("FarmCtl") == null:
		var c := FarmCtl.new()
		c.name = "FarmCtl"
		root.add_child(c)
	FarmHands.register()
	if root.get_node_or_null("FarmYard") == null:
		var y := FarmYard.new()
		y.name = "FarmYard"
		root.add_child(y)
		yard = y


# ------------------------------------------------------------------ animals: what the shared files call
static var yard: Node = null           # the FarmYard of the world on screen (or null)


static func _tell_all(text: String) -> void:
	if not _quiet:
		Game._announce(text)


## One animal row by id ({} = no such animal).
static func animal(id: int) -> Dictionary:
	return _animal(id)


## Host: put a loose bird of the ranch into the world (the run-down start: Grandpa's hens Pepper and Biscuit).
## It pecks about near `pos` until somebody catches it (E), carries it to a coop and lets it go there.
## Returns the animal's id (0 = the ranch is full or the species is unknown). The story hears "caught".
static func add_loose(type: String, animal_name: String, pos: Vector3) -> int:
	return FarmMarket.add_loose(type, animal_name, pos)


## Game._clean_animals: bring the farm's fields of a row from a save or from the host into shape.
static func clean_row(row: Dictionary, src: Dictionary) -> void:
	var h: Variant = src.get("house")
	row["house"] = String(h).substr(0, 12) if h is String else ""
	row["keeps"] = is_same(src.get("keeps"), true)
	var at: Variant = src.get("at")
	var ats := String(at).substr(0, 24) if at is String else "house"
	var ok := ats in ["house", "market", "deliver", "loose"]
	for pre: String in ["crate:", "lead:", "veh:"]:
		if ats.begins_with(pre) and ats.length() > pre.length():
			ok = true
	row["at"] = ats if ok else "house"
	if row["at"] == "deliver":
		row["dd"] = int(clampf(Game._num(src.get("dd"), 0.0), 0.0, 1000000.0))
	if row["at"] == "loose":
		row["lx"] = clampf(Game._num(src.get("lx"), 0.0), -100000.0, 100000.0)
		row["lz"] = clampf(Game._num(src.get("lz"), 0.0), -100000.0, 100000.0)


## "" when the market sells one more of this species, else why not.
static func buy_reason(type: String) -> String:
	if Game.animals.size() >= Defs.FULL_ANIMAL_CAP:
		return "The ranch has %d animals: that is as many as it can look after." % Defs.FULL_ANIMAL_CAP
	if FarmMarket.waiting().size() >= FarmMarket.MAX_WAITING:
		return "The market yard is full of your animals. Bring them home first."
	return ""


## Host: somebody bought an animal (it waits at the market).
static func bought(peer: int, type: String) -> void:
	StoryExt.note("bought", type, 1, peer)
	var nm := Defs.an(Defs.animal_name(type))
	if FarmHouses.is_bird(type):
		_tell_all("%s bought %s. It waits in the market yard: take it home in a poultry crate (E at the yard), or have it delivered." % [Net.player_name(peer), nm])
	else:
		_tell_all("%s bought %s. It waits in the market yard: bring it home, or have it delivered (E at the yard)." % [Net.player_name(peer), nm])


## Host: eggs, milk, wool into the player's hands (the items seat), and the story hears about it.
static func hand_out(peer: int, item: String, n: int) -> void:
	var where := FarmHands.give_product(peer, item, n)
	StoryExt.note("collected", item, n, peer)
	if where == "hands":
		_say(peer, "+%s" % Defs.count_text(item, n))
	else:
		_say(peer, "+%s (your hands are full: in the ranch storage)" % Defs.count_text(item, n))


## Where an animal is drawn: {} = not in the world right now (in a crate, on Bramble's truck), else
## {"key": text that changes when it moves house, "rect": the ground it walks on, "eat": [trough, side]}.
static func place_of(a: Dictionary) -> Dictionary:
	var at := String(a.get("at", "house"))
	if at == "market":
		var r := FarmMarket.yard()
		return {"key": "market", "rect": r, "eat": [Vector3(r.position.x + 1.2, 0.0, r.position.y + 1.0), Vector3(0, 0, 1)]}
	if at == "loose":
		var lr := FarmMarket.loose_rect(a)
		return {"key": "loose:%.1f,%.1f" % [lr.get_center().x, lr.get_center().y], "rect": lr, "eat": [Vector3(lr.get_center().x, 0.0, lr.get_center().y), Vector3(0, 0, 1)]}
	if at.begins_with("veh:") or at.begins_with("lead:"):
		# riding in a pickup bed or a trailer (every PC stands it in the bed: Animal._ride), or on a rope (the host
		# walks it behind its player). The rect only says where a new node first appears: by the vehicle / player.
		var c := FarmLead._veh_pos(at.substr(4)) if at.begins_with("veh:") else FarmHouses.peer_pos(at.substr(5).to_int())
		if c == Vector3.INF:
			c = FarmMarket.yard_center()
		return {"key": at, "rect": Rect2(c.x - 1.5, c.z - 1.5, 3.0, 3.0), "eat": [c, Vector3(0, 0, 1)], "jump": false}
	if at != "house":
		return {}
	var id := FarmHouses.house_of(a)
	if id == "":
		return {}
	return {"key": id, "rect": FarmHouses.yard(id), "eat": FarmHouses.eat_spot(id)}


## The hunting seat calls this on the host when a farm animal is taken for meat (8.5): the animal leaves the
## ranch. Returns its row (type, name, grown, born ...) or {} when it may not be taken (unknown, a baby,
## not grown yet, or marked "Keeps") - on {} do nothing.
static func take_for_meat(id: int) -> Dictionary:
	var a := _animal(id)
	if a.is_empty() or is_same(a.get("keeps"), true) or Game.is_baby(a):
		return {}
	var def: Dictionary = Defs.animal(String(a.type))
	if def.has("grow_days") and not is_same(a.get("grown"), true):
		return {}
	Game.animals.erase(a)
	Game._mark("animals")
	return a


## The hunting seat's butcher post: the animals this player leads on the rope (rows; any PC). A grown one that is
## not "Keeps" can be handed over with take_for_meat(id).
static func led_by(peer: int) -> Array:
	return FarmLead.led_by(peer)


## "" when this animal may be butchered, else the line to show (any PC).
static func meat_reason(id: int) -> String:
	var a := _animal(id)
	if a.is_empty():
		return "That animal is gone."
	if is_same(a.get("keeps"), true):
		return "%s is marked Keeps (the heart on its card)." % Game.cap_first(Game.animal_label(a))
	if Game.is_baby(a) or (Defs.animal(String(a.type)).has("grow_days") and not is_same(a.get("grown"), true)):
		return "Only grown animals can be butchered."
	return ""


## The build seat tells us that a building was finished, taken down or loaded (every PC).
static func on_build_changed() -> void:
	if Game.multiplayer.is_server() and FarmHouses.tidy():
		Game._mark("animals")
		Game.ext_sync("farm")
	if yard != null and is_instance_valid(yard):
		yard.call("queue_refresh")


## "" when the build seat may take this building down, else why not (a house with animals in it stays).
static func unsite_reason(site_id: int) -> String:
	var id := "s%d" % site_id
	var n := FarmHouses.count_in(id)
	if n > 0:
		return "%d animals live in the %s. Move or sell them first." % [n, FarmHouses.label(id)]
	return ""


## Host, before any request is handled: while the items seat is not built, a poultry crate with birds in it
## is one of the old carried crates - it must not be thrown away (X), stored in the barn or stuffed in a backpack.
static func guard(peer: int, action: String, args: Array) -> bool:
	if FarmHands.items_live():
		# X with a caught bird in the arms: she is set down and runs loose there (not a thing lying on the ground)
		if (action == "items_drop" or action == "drop_carry") and FarmHands.holds_bird(peer):
			FarmMarket.release(peer)
			return true
		# X with empty hands while leading animals: let go of the rope
		if (action == "items_drop" or action == "drop_carry") and not Game.carry.has(peer) and FarmLead.let_go(peer):
			_say(peer, "You let go of the rope. Take it again with E.")
			return true
		return false
	match action:
		"drop_carry", "store_carry", "stash":
			var n := FarmHands._old_crate(String(Game.carry.get(peer, "")))
			if n <= 0:
				return false
			if FarmHands.holds_bird(peer):
				if action == "drop_carry":
					FarmMarket.release(peer)       # X sets a carried bird down: it runs loose where you stand
				return true
			if FarmMarket.in_crate(n).is_empty():
				return action == "store_carry"    # an empty crate may be put down or stashed, not stored as goods
			_say(peer, "There are birds in this crate. Let them out at a chicken house (E) or load the crate on a pickup.")
			return true
		"unload_storage":
			# crates of birds stay on the truck when the rest of the load goes into the storage
			var vname := Game._str_arg(args, 0)
			var arr: Array = Game.goods.get(vname, [])
			var birds: Array = []
			var rest: Array = []
			for b: Variant in arr:
				if FarmHands._old_crate(String(b)) > 0:
					birds.append(b)
				else:
					rest.append(b)
			if birds.is_empty():
				return false
			Game.goods[vname] = rest
			Game._handle(peer, action, args)
			var now: Array = Game.goods.get(vname, [])
			now.append_array(birds)
			Game.goods[vname] = now
			Game._broadcast_goods(vname)
			return true
	return false


## Host, twice a second (from FarmYard): deliveries, lost crates, new houses.
static func host_tick() -> void:
	if FarmMarket.tick(Game.day, fmod(Game.minutes / 60.0, 24.0)):
		Game._mark("animals")
	if FarmLead.tick():
		Game._mark("animals")
	# a pen of the map that nobody has watered yet (a new ranch, an old save) starts half a day full;
	# FarmHouses.water[pen] = 0.0 (the run-down start) makes it empty instead
	var fresh := false
	for pen: String in RanchSpots.PENS:
		if not FarmHouses.water.has(pen):
			FarmHouses.water[pen] = Game.abs_hours() + 12.0
			fresh = true
	if fresh:
		Game.ext_sync("farm")


# ------------------------------------------------------------------ rules (same on every PC)
## Extra bottles of milk for a good job: 0 or MILK_BONUS_MAX.
static func milk_bonus(quality: int, kicks: int, secs: float) -> int:
	if quality >= MILK_GOOD_QUALITY and kicks <= 0 and secs >= MILK_MIN_SEC:
		return MILK_BONUS_MAX
	return 0


## Head start for carefully planted seeds, as a part (0..PLANT_HEAD_MAX) of the first growth stage.
static func plant_head(care: int, secs: float) -> float:
	if secs < PLANT_MIN_SEC:
		return 0.0
	return clampf((float(care) - 50.0) / 50.0, 0.0, 1.0) * PLANT_HEAD_MAX


## A cow that can be milked by hand right now.
static func cow_ok(a: Dictionary) -> bool:
	return not a.is_empty() and MILKABLE.has(String(a.get("type", ""))) and bool(a.get("ready", false)) and not Game.is_baby(a)


## A field plot that is prepared (tilled, nothing growing). The tree lot keeps the quick way.
static func plot_ok(i: int) -> bool:
	if i < 0 or i >= Game.TREE_LOT_FIRST or i >= Game.plots.size():
		return false
	var pl: Dictionary = Game.plots[i]
	return bool(pl.get("t", false)) and String(pl.get("c", "")) == ""


## Seeds that go into a field plot (no pine saplings).
static func seed_ok(seed: String) -> bool:
	return Defs.ITEMS.has(seed) and String(Defs.ITEMS[seed].get("kind", "")) == "seed" and String(Defs.ITEMS[seed].get("crop", "")) != "xmas_tree" \
		and Defs.CROPS.has(String(Defs.ITEMS[seed].get("crop", "")))


## What a player is busy with: "" or "m<cow id>" / "p<plot>".
static func job_of(peer: int) -> String:
	for id: int in milk:
		if int(milk[id]) == peer:
			return "m%d" % id
	for i: int in plant:
		if int(plant[i]) == peer:
			return "p%d" % i
	return ""


static func _say(peer: int, text: String) -> void:
	if not _quiet:
		Game._toast_to(peer, text)


## Field seeds the ranch has in store right now, in the shop order.
static func seeds_in_store() -> Array[String]:
	var out: Array[String] = []
	for sd: String in Defs.SEED_ORDER:
		if seed_ok(sd) and int(Game.inventory.get(sd, 0)) > 0:
			out.append(sd)
	return out


static func _animal(id: int) -> Dictionary:
	for a: Dictionary in Game.animals:
		if int(a.get("id", 0)) == id:
			return a
	return {}


static func _age(key: String) -> float:
	if _test_age >= 0.0:
		return _test_age
	if not _t0.has(key):
		return 9999.0
	return float(Time.get_ticks_msec() - int(_t0[key])) / 1000.0


static func _release_milk(id: int) -> void:
	if milk.has(id):
		milk.erase(id)
		_t0.erase("m%d" % id)
		Game.ext_sync("farm")


static func _release_plant(i: int) -> void:
	if plant.has(i):
		plant.erase(i)
		_t0.erase("p%d" % i)
		Game.ext_sync("farm")


static func _release_peer(peer: int) -> void:
	for id: int in milk.keys():
		if int(milk[id]) == peer:
			_release_milk(id)
	for i: int in plant.keys():
		if int(plant[i]) == peer:
			_release_plant(i)


static func _peer_here(peer: int) -> bool:
	return peer == Net.my_id() or Net.players.has(peer)


## Host, twice a second: give back claims of players who left, of cows that were milked the quick way
## meanwhile, of plots somebody planted meanwhile, and claims that are simply too old.
static func tidy() -> void:
	for id: int in milk.keys():
		if not _peer_here(int(milk[id])) or not cow_ok(_animal(id)) or _age("m%d" % id) > CLAIM_MAX_SEC:
			_release_milk(id)
	for i: int in plant.keys():
		if not _peer_here(int(plant[i])) or not plot_ok(i) or _age("p%d" % i) > CLAIM_MAX_SEC:
			_release_plant(i)


## Host only. A player asked for something: Game.request("farm_<verb>", [args]) arrives here.
static func handle(peer: int, action: String, args: Array) -> bool:
	match action:
		"farm_milk_start":
			var id := Game._int_arg(args, 0, 1, 1 << 30)
			if id < 1:
				return true
			var a := _animal(id)
			if not cow_ok(a):
				_say(peer, "She has no milk right now.")
				return true
			if milk.has(id):
				if int(milk[id]) != peer:
					_say(peer, "%s is already milking her." % Net.player_name(int(milk[id])))
				return true
			if job_of(peer) != "" or milk.size() >= MAX_CLAIMS:
				return true
			milk[id] = peer
			_t0["m%d" % id] = Time.get_ticks_msec()
			Game.ext_sync("farm")
		"farm_milk_done":
			var id := Game._int_arg(args, 0, 1, 1 << 30)
			var quality := Game._int_arg(args, 1, 0, 100)
			var kicks := Game._int_arg(args, 2, 0, 20)
			if id < 1 or quality < 0 or kicks < 0 or not milk.has(id) or int(milk[id]) != peer:
				return true
			var secs := _age("m%d" % id)
			_release_milk(id)
			var a := _animal(id)
			if not cow_ok(a):
				return true
			var def: Dictionary = Defs.animal(String(a.type))
			var prod := String(def.product)
			if prod == "":
				return true
			var bonus := milk_bonus(quality, kicks, secs)
			var got := clampi(int(def.get("yield", 1)), 1, 20) + bonus
			a.ready = false
			a.next = Game.abs_hours() + float(def.every_h)
			Game.inventory[prod] = int(Game.inventory.get(prod, 0)) + got
			Game._add_xp(3 + bonus)
			var note := "a calm, clean milking: one extra" if bonus > 0 else ("she kicked the bucket: no extra" if kicks > 0 else "milked by hand")
			_say(peer, "+%s (in the ranch storage) - %s" % [Defs.count_text(prod, got), note])
			Game._mark("animals")
			Game._mark("econ")
		"farm_plant_start":
			var i := Game._int_arg(args, 0, 0, Game.TREE_LOT_FIRST - 1)
			if i < 0:
				return true
			if not plot_ok(i):
				_say(peer, "This plot is not ready for seeds.")
				return true
			if plant.has(i):
				if int(plant[i]) != peer:
					_say(peer, "%s is already planting here." % Net.player_name(int(plant[i])))
				return true
			if job_of(peer) != "" or plant.size() >= MAX_CLAIMS:
				return true
			plant[i] = peer
			_t0["p%d" % i] = Time.get_ticks_msec()
			Game.ext_sync("farm")
		"farm_plant_done":
			var i := Game._int_arg(args, 0, 0, Game.TREE_LOT_FIRST - 1)
			var seed := Game._str_arg(args, 1)
			var care := Game._int_arg(args, 2, 0, 100)
			if i < 0 or care < 0 or not plant.has(i) or int(plant[i]) != peer:
				return true
			var secs := _age("p%d" % i)
			_release_plant(i)
			if not plot_ok(i) or not seed_ok(seed):
				return true
			if int(Game.inventory.get(seed, 0)) <= 0:
				_say(peer, "No %s left in the ranch storage. Buy more at Holly's General & Seed." % Defs.plural_name(seed))
				return true
			var crop := String(Defs.ITEMS[seed].crop)
			var head := plant_head(care, secs)
			Game.inventory[seed] = int(Game.inventory[seed]) - 1
			# planted, covered and watered in one go; careful work starts a little ahead
			Game.plots[i] = {"t": true, "c": crop, "s": 0, "g": head * float(Defs.CROPS[crop].hours), "w": true}
			Game._add_xp(2 if head > 0.0 else 1)
			var cname := String(Defs.CROPS[crop].name).to_lower()
			if head > 0.0:
				_say(peer, "Planted and watered the %s with care: a %d%% head start." % [cname, int(round(head * 100.0))])
			else:
				_say(peer, "Planted and watered the %s." % cname)
			Game._mark("plot", i)
			Game._mark("econ")
		"farm_stop":
			_release_peer(peer)
		_:
			if not FarmMarket.handle(peer, action, args) and not FarmLead.handle(peer, action, args):
				FarmCare.handle(peer, action, args)
			return true   # an unknown farm_ word: ours, and ignored
	return true


## Host state: who is busy where. Small (a few numbers), sent to everyone on change and to late joiners.
static func state() -> Dictionary:
	var m := {}
	for id: int in milk:
		m[str(id)] = int(milk[id])
	var p := {}
	for i: int in plant:
		p[str(i)] = int(plant[i])
	return {"m": m, "p": p, "h": FarmHouses.state(), "c": FarmMarket.next_crate, "r": FarmLead.state(), "s": FarmMarket.sale_state()}


## Take a state from a save file or from the host. {} means a brand-new game: reset to defaults.
static func apply_state(d: Dictionary) -> void:
	milk = {}
	plant = {}
	var hv: Variant = d.get("h")
	FarmHouses.apply_state(hv if hv is Dictionary else {})
	FarmMarket.next_crate = clampi(int(Game._num(d.get("c"), 1.0)), 1, FarmMarket.MAX_CRATE)
	FarmLead.apply_state(d.get("r"))
	FarmMarket.apply_sale_state(d.get("s"))
	if yard != null and is_instance_valid(yard):
		yard.call("queue_refresh")
	if Game.multiplayer.is_server():
		# a save file or a new game on the host: nobody is sitting anywhere yet
		_t0 = {}
		return
	milk = _read_claims(d.get("m"), 1, 1 << 30)
	plant = _read_claims(d.get("p"), 0, Game.TREE_LOT_FIRST - 1)


static func _read_claims(v: Variant, lo: int, hi: int) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k: Variant in (v as Dictionary):
		if out.size() >= MAX_CLAIMS:
			break
		var ks := str(k)
		var val: Variant = (v as Dictionary)[k]
		if not ks.is_valid_int() or (typeof(val) != TYPE_INT and typeof(val) != TYPE_FLOAT):
			continue
		var key := ks.to_int()
		var peer := int(val)
		if key < lo or key > hi or peer < 1:
			continue
		out[key] = peer
	return out


# ------------------------------------------------------------------ rule checks
## Rule checks for the unit tests: a list of failure texts, empty = all good.
static func selftest() -> Array:
	var fails: Array = []
	var keep_animals: Array = Game.animals.duplicate(true)
	var keep_plots: Array = Game.plots.duplicate(true)
	var keep_inv: Dictionary = Game.inventory.duplicate(true)
	var keep_xp: int = Game.xp
	var keep_milk := milk.duplicate()
	var keep_plant := plant.duplicate()
	var keep_t0 := _t0.duplicate()
	var keep_dirty: Dictionary = Game._dirty.duplicate(true)
	_quiet = true
	milk = {}
	plant = {}
	_t0 = {}
	# --- bonus bounds
	for q in range(-50, 200, 7):
		for k in [0, 1, 5]:
			for s in [0.0, 4.9, 5.0, 60.0, 9999.0]:
				var b := milk_bonus(q, k, s)
				if b < 0 or b > MILK_BONUS_MAX:
					fails.append("milk bonus out of bounds for quality %d" % q)
				if b > 0 and (q < MILK_GOOD_QUALITY or k > 0 or s < MILK_MIN_SEC):
					fails.append("milk bonus given for poor work (q %d, kicks %d, %.1f s)" % [q, k, s])
				var h := plant_head(q, s)
				if h < 0.0 or h > PLANT_HEAD_MAX + 0.0001:
					fails.append("planting head start out of bounds for care %d" % q)
				if h > 0.0 and (q <= 50 or s < PLANT_MIN_SEC):
					fails.append("planting head start given for poor work (care %d, %.1f s)" % [q, s])
	if milk_bonus(100, 0, 30.0) != MILK_BONUS_MAX or absf(plant_head(100, 30.0) - PLANT_HEAD_MAX) > 0.0001:
		fails.append("perfect work does not get the full bonus")
	# --- a test cow and a test plot
	var cid := 900001
	Game.animals = [{"id": cid, "type": "cow", "ready": true, "next": 0.0, "grown": false, "growth": 0.0, "pet": -1, "pets": 0, "age": 1.0, "born": -1, "name": "", "due": 0.0, "bred": -99},
		{"id": cid + 1, "type": "cow", "ready": false, "next": 0.0, "grown": false, "growth": 0.0, "pet": -1, "pets": 0, "age": 1.0, "born": -1, "name": "", "due": 0.0, "bred": -99},
		{"id": cid + 2, "type": "chicken", "ready": true, "next": 0.0, "grown": false, "growth": 0.0, "pet": -1, "pets": 0, "age": 1.0, "born": -1, "name": "", "due": 0.0, "bred": -99},
		{"id": cid + 3, "type": "cow", "ready": true, "next": 0.0, "grown": false, "growth": 0.0, "pet": -1, "pets": 0, "age": 0.4, "born": 1, "name": "", "due": 0.0, "bred": -99}]
	var a_peer := 77
	var b_peer := 78
	var milk0 := int(Game.inventory.get("milk", 0))
	# ready-state rules
	handle(a_peer, "farm_milk_start", [cid + 1])
	handle(a_peer, "farm_milk_start", [cid + 2])
	handle(a_peer, "farm_milk_start", [cid + 3])
	handle(a_peer, "farm_milk_start", [424242])
	if not milk.is_empty():
		fails.append("a cow that is not ready, a chicken, a calf or a missing animal could be claimed")
	# bad requests
	for bad: Array in [[], ["x"], [1.5], [-3], [null], [cid, cid], [true]]:
		handle(a_peer, "farm_milk_start", bad if bad != [cid, cid] else [0])
		handle(a_peer, "farm_milk_done", bad)
		handle(a_peer, "farm_plant_start", bad if bad != [cid, cid] else [9999])
		handle(a_peer, "farm_plant_done", bad)
	if not milk.is_empty() or not plant.is_empty() or int(Game.inventory.get("milk", 0)) != milk0:
		fails.append("a bad request changed something")
	if not handle(a_peer, "farm_nonsense", [1]):
		fails.append("an unknown farm_ word is not swallowed")
	# claim, double claim
	handle(a_peer, "farm_milk_start", [cid])
	if int(milk.get(cid, 0)) != a_peer:
		fails.append("a ready cow could not be claimed")
	handle(b_peer, "farm_milk_start", [cid])
	if int(milk.get(cid, 0)) != a_peer:
		fails.append("a second player took over a claimed cow")
	# somebody who does not hold the claim reports a result
	handle(b_peer, "farm_milk_done", [cid, 100, 0])
	if int(Game.inventory.get("milk", 0)) != milk0 or not bool(Game.animals[0].ready):
		fails.append("a player without the claim got milk")
	# out-of-range result
	handle(a_peer, "farm_milk_done", [cid, 101, 0])
	handle(a_peer, "farm_milk_done", [cid, 100, -1])
	if int(Game.inventory.get("milk", 0)) != milk0:
		fails.append("an out-of-range result was accepted")
	# too fast = usual milk, no bonus
	_test_age = 1.0
	handle(a_peer, "farm_milk_done", [cid, 100, 0])
	if int(Game.inventory.get("milk", 0)) != milk0 + 1:
		fails.append("a too-fast milking did not give exactly the usual milk")
	if milk.has(cid) or bool(Game.animals[0].ready):
		fails.append("the cow is still claimed or ready after milking")
	# no double harvest: the same result again, and a new claim on the empty cow
	handle(a_peer, "farm_milk_done", [cid, 100, 0])
	handle(a_peer, "farm_milk_start", [cid])
	if int(Game.inventory.get("milk", 0)) != milk0 + 1 or milk.has(cid):
		fails.append("the milk could be collected twice")
	# a good job = usual + bonus, a kick = usual only
	Game.animals[0].ready = true
	_test_age = 20.0
	handle(a_peer, "farm_milk_start", [cid])
	handle(a_peer, "farm_milk_done", [cid, 92, 0])
	if int(Game.inventory.get("milk", 0)) != milk0 + 2 + MILK_BONUS_MAX:
		fails.append("a good milking did not give the usual milk plus the bonus")
	Game.animals[0].ready = true
	handle(a_peer, "farm_milk_start", [cid])
	handle(a_peer, "farm_milk_done", [cid, 92, 1])
	if int(Game.inventory.get("milk", 0)) != milk0 + 3 + MILK_BONUS_MAX:
		fails.append("a milking with a kick still got the bonus")
	# one job per player; stop gives the claim back
	Game.animals[0].ready = true
	Game.animals[1].ready = true
	handle(a_peer, "farm_milk_start", [cid])
	handle(a_peer, "farm_milk_start", [cid + 1])
	if milk.size() != 1:
		fails.append("one player holds two cows")
	handle(a_peer, "farm_stop", [])
	if not milk.is_empty():
		fails.append("farm_stop did not give the cow back")
	# a claim of somebody who is not in the game is tidied away; so is a claim on a cow milked the quick way
	handle(a_peer, "farm_milk_start", [cid])
	tidy()
	if not milk.is_empty():
		fails.append("the claim of a player who left stays forever")
	# --- planting
	var pi := 3
	while Game.plots.size() <= pi:
		Game.plots.append({"t": false, "c": "", "s": 0, "g": 0.0, "w": false})
	Game.plots[pi] = {"t": false, "c": "", "s": 0, "g": 0.0, "w": false}
	Game.inventory["seed_carrot"] = 2
	handle(a_peer, "farm_plant_start", [pi])
	if plant.has(pi):
		fails.append("an untilled plot could be claimed")
	Game.plots[pi].t = true
	handle(a_peer, "farm_plant_start", [Game.TREE_LOT_FIRST])
	if not plant.is_empty():
		fails.append("the tree lot could be claimed")
	handle(a_peer, "farm_plant_start", [pi])
	handle(b_peer, "farm_plant_start", [pi])
	if int(plant.get(pi, 0)) != a_peer:
		fails.append("plot claim / double claim is wrong")
	handle(b_peer, "farm_plant_done", [pi, "seed_carrot", 100])
	handle(a_peer, "farm_plant_done", [pi, "seed_carrot", 400])
	if String(Game.plots[pi].c) != "":
		fails.append("a wrong planting result was accepted")
	handle(a_peer, "farm_plant_done", [pi, "seed_xmas_tree", 100])
	if String(Game.plots[pi].c) != "" or plant.has(pi):
		fails.append("a pine sapling went into a field plot (or the claim stayed)")
	handle(a_peer, "farm_plant_start", [pi])
	handle(a_peer, "farm_plant_done", [pi, "seed_carrot", 100])
	var hours := float(Defs.CROPS["carrot"].hours)
	if String(Game.plots[pi].c) != "carrot" or not bool(Game.plots[pi].w) or int(Game.inventory.get("seed_carrot", 0)) != 1:
		fails.append("careful planting did not plant, water and use one seed")
	if float(Game.plots[pi].g) < 0.0 or float(Game.plots[pi].g) > PLANT_HEAD_MAX * hours + 0.001 or float(Game.plots[pi].g) <= 0.0:
		fails.append("the head start is missing or too big")
	# no second planting on the same plot
	handle(a_peer, "farm_plant_start", [pi])
	handle(a_peer, "farm_plant_done", [pi, "seed_carrot", 100])
	if plant.has(pi) or int(Game.inventory.get("seed_carrot", 0)) != 1:
		fails.append("a planted plot could be planted again")
	# no seeds left
	Game.plots[pi] = {"t": true, "c": "", "s": 0, "g": 0.0, "w": false}
	Game.inventory["seed_carrot"] = 0
	handle(a_peer, "farm_plant_start", [pi])
	handle(a_peer, "farm_plant_done", [pi, "seed_carrot", 100])
	if String(Game.plots[pi].c) != "":
		fails.append("planted without a seed in the storage")
	# sloppy work: planted, no head start
	Game.inventory["seed_carrot"] = 1
	handle(a_peer, "farm_plant_start", [pi])
	handle(a_peer, "farm_plant_done", [pi, "seed_carrot", 30])
	if String(Game.plots[pi].c) != "carrot" or float(Game.plots[pi].g) != 0.0:
		fails.append("sloppy planting got a head start")
	# --- late joiner: the state round trip keeps the claims and drops rubbish
	milk = {5: 3}
	plant = {7: 4}
	var st := state()
	if var_to_bytes(st).size() > 600:
		fails.append("the farm state is too big")
	var back_m := _read_claims(JSON.parse_string(JSON.stringify(st)).get("m"), 1, 1 << 30)
	var back_p := _read_claims(st.get("p"), 0, Game.TREE_LOT_FIRST - 1)
	if int(back_m.get(5, 0)) != 3 or int(back_p.get(7, 0)) != 4:
		fails.append("claims do not survive the trip to a late joiner")
	if not _read_claims({"x": 1, "3": "a", "-4": 2, "9": -1, "99999": 2}, 0, 23).is_empty() or not _read_claims("nonsense", 0, 23).is_empty():
		fails.append("rubbish claims are accepted from a state")
	# --- put everything back
	_test_age = -1.0
	_quiet = false
	milk = keep_milk
	plant = keep_plant
	_t0 = keep_t0
	Game.animals = keep_animals
	Game.plots = keep_plots
	Game.inventory = keep_inv
	Game.xp = keep_xp
	Game._dirty = keep_dirty
	fails.append_array(FarmTests.run())     # the animals of the full version: houses, market, crate, care, keepers
	return fails


## Screenshot / test helper: `--shot ext_farm...` lands here (see farm_shots.gd).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await FarmShots.run(mode, main, player)
