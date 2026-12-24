class_name FarmHands
extends RefCounted
## Farm seat: the one place where animals meet the ITEMS seat (docs/full/GAME_DESIGN.md 18.4).
## Everything the farm hands to a player or takes from one goes through here:
##   - the poultry crate: item kind "poultry_crate", qty 1, data = the crate's number (the birds in it are the
##     animal rows whose "at" is "crate:<number>")
##   - products (egg, milk ...): ItemsExt.give(peer, kind, qty)
##   - a feed sack: kind "feed" in the hands, or from piles / storage near the house (ItemsExt.consume_near)
##   - water: kind "bucket" in the hands with data > 0 (1 = water); the farm hands back the empty one (data 0)
## UNTIL THE ITEMS SEAT IS BUILT its functions answer "nothing" (the step 0 stub). Then - and only then - the
## old carry strings of the first playtest stand in, so the whole loop can be played today:
##   crate   -> Game.carry "goods:poultry_crate:<number>"  (rides in a pickup bed like every crate)
##   product -> Game.carry "goods:<item>:<count>" (a crate of eggs in the hands), else the ranch storage
##   feed    -> a carried "goods:feed:n" crate, else one bag from the ranch storage (as before)
##   water   -> straight from the well (no bucket yet)
## The moment scripts/ext/items/items_defs.gd exists the stand-ins switch themselves off.

const CRATE := "poultry_crate"
const CRATE_BIRDS := 4
const BIRD := "live_bird"            # one bird carried in the arms (a caught hen): data = its "crate" number

static var _live := -1


## True once the items seat is really there (its own files exist).
static func items_live() -> bool:
	if _live < 0:
		_live = 1 if ResourceLoader.exists("res://scripts/ext/items/items_defs.gd") else 0
	return _live == 1


## Tell the items seat what our things are (safe before the world exists).
static func register() -> void:
	if not items_live() or not ItemsDefs.known(CRATE):    # the items seat has its own crate row (model, size): keep it
		ItemsExt.register_kind(CRATE, {"size": "hand", "pile": 1, "slot": 1, "name": "Poultry crate", "model": "res://assets/models/full/farm/poultry_crate.glb"})
	# always ours: Defs.ITEMS also names "live_bird" (a small thing there), and a bird in the arms is held, not pocketed
	ItemsExt.register_kind(BIRD, {"size": "hand", "pile": 1, "slot": 1, "hand": 1, "stack": 1, "name": "Hen", "model": "poultry_crate"})


static func _old_crate(s: String) -> int:
	var g := Defs.parse_goods(s)
	return int(g[1]) if String(g[0]) == CRATE or String(g[0]) == BIRD else 0


## True when the carried thing is one bird in the arms (not a crate).
static func holds_bird(peer: int) -> bool:
	var h := ItemsExt.held(peer)
	if h.size() >= 3 and String(h[0]) == BIRD:
		return true
	return String(Defs.parse_goods(String(Game.carry.get(peer, "")))[0]) == BIRD


## The number of the poultry crate this player holds (0 = none).
static func held_crate(peer: int) -> int:
	var h := ItemsExt.held(peer)
	if h.size() >= 3 and (String(h[0]) == CRATE or String(h[0]) == BIRD):
		return int(h[2])
	return _old_crate(String(Game.carry.get(peer, "")))


static func hands_free(peer: int) -> bool:
	return ItemsExt.held(peer).is_empty() and not Game.carry.has(peer)


## Host: a crate with this number into the player's hands (kind BIRD: one bird in the arms).
static func give_crate(peer: int, n: int, kind: String = CRATE) -> bool:
	if ItemsExt.give(peer, kind, 1, n):
		return true
	if items_live() or Game.carry.has(peer):
		return false
	Game._set_carry(peer, "goods:%s:%d" % [kind, n])
	return true


## Host: the birds in the crate a player holds changed - everybody's picture of it is drawn again.
## (An emptied crate stays in the hands: it is yours, and the market fills it again.)
static func refresh_crate(peer: int) -> void:
	if holds_bird(peer) and FarmMarket.in_crate(held_crate(peer)).is_empty():
		drop_crate(peer)          # the bird is out of the arms: nothing is left to hold
		return
	var s := String(Game.carry.get(peer, ""))
	if _old_crate(s) > 0 or shows_birds(s):
		Game._set_carry(peer, s)


## Host: the same for the crates that ride on vehicles.
static func refresh_trucks() -> void:
	for vname: Variant in Game.goods:
		for b: Variant in (Game.goods[vname] as Array):
			if _old_crate(String(b)) > 0:
				Game._broadcast_goods(String(vname))
				break


## Host: take the crate out of the player's hands (it was emptied or given back).
static func drop_crate(peer: int) -> void:
	var h := ItemsExt.held(peer)
	if h.size() >= 3 and (String(h[0]) == CRATE or String(h[0]) == BIRD):
		ItemsExt.take_held(peer)
	elif _old_crate(String(Game.carry.get(peer, ""))) > 0:
		Game._set_carry(peer, "")


## The numbers of the poultry crates that ride in a vehicle (its bed and its trailer). Any PC.
static func crates_in(vname: String) -> Array:
	var out: Array = []
	for it: Variant in ItemsExt.load_of(vname):
		if it is Array and (it as Array).size() >= 3 and String(it[0]) == CRATE and int(it[2]) > 0:
			out.append(int(it[2]))
	for b: Variant in (Game.goods.get(vname, []) as Array):
		var n := _old_crate(String(b))
		if n > 0:
			out.append(n)
	return out


## Host (stand-in days only): every crate number that is still somewhere - in hands, backpacks or a vehicle.
static func old_crates_alive() -> Dictionary:
	var out := {}
	for peer: Variant in Game.carry:
		var n := _old_crate(String(Game.carry[peer]))
		if n > 0:
			out[n] = true
	for vname: Variant in Game.goods:
		for b: Variant in (Game.goods[vname] as Array):
			var n := _old_crate(String(b))
			if n > 0:
				out[n] = true
	for peer: Variant in Game.backpacks:
		for b: Variant in Game.backpack_items(int(peer)):
			var n := _old_crate(String(b))
			if n > 0:
				out[n] = true
	return out


## The items seat's word for a crate or a caught bird in the hands ("item:poultry_crate:1:<n>"): drawn by the
## farm, with the birds that are in it (every PC; Player._on_carry_changed).
static func shows_birds(item: String) -> bool:
	return item.begins_with("item:%s:" % CRATE) or item.begins_with("item:%s:" % BIRD)


static func carry_visual(item: String) -> Node3D:
	var h := ItemsDefs.from_carry(item)
	var n := int(h[2]) if h.size() >= 3 else 0
	if item.begins_with("item:%s:" % BIRD):
		return FarmYard.bird_model(FarmMarket.in_crate(n))
	return FarmYard.crate_model(FarmMarket.in_crate(n))


## Host (items seat built): every crate number that is still a thing somewhere - in hands, on the ground, in a
## vehicle bed or a backpack.
static func item_crates_alive() -> Dictionary:
	var out := {}
	for id: Variant in ItemsExt.rows:
		var r: Array = ItemsExt.rows[id]
		var k := String(r[ItemsExt.I_KIND])
		if (k == CRATE or k == BIRD) and int(r[ItemsExt.I_DATA]) > 0:
			out[int(r[ItemsExt.I_DATA])] = true
	for peer: Variant in Game.carry:
		var h := ItemsDefs.from_carry(String(Game.carry[peer]))
		if h.size() >= 3 and (String(h[0]) == CRATE or String(h[0]) == BIRD) and int(h[2]) > 0:
			out[int(h[2])] = true
	return out


## Host: hand a product to the player. Returns "hands" or "storage" (where it went).
static func give_product(peer: int, item: String, n: int) -> String:
	if ItemsExt.give(peer, item, n):
		return "hands"
	if not items_live():
		var held := String(Game.carry.get(peer, ""))
		if held == "":
			Game._set_carry(peer, "goods:%s:%d" % [item, n])
			return "hands"
		var g := Defs.parse_goods(held)
		if String(g[0]) == item and int(g[1]) + n <= 60:
			Game._set_carry(peer, "goods:%s:%d" % [item, int(g[1]) + n])
			return "hands"
	Game.inventory[item] = int(Game.inventory.get(item, 0)) + n
	return "storage"


## Does this player have feed to hand (in the hands, on a pile near `pos`, or - stand-in days - in the storage)?
static func has_feed(peer: int, pos: Vector3) -> bool:
	var h := ItemsExt.held(peer)
	if h.size() >= 2 and String(h[0]) == "feed":
		return true
	if ItemsExt.count_near(pos, "feed") > 0:
		return true
	if items_live():
		return false
	return String(Defs.parse_goods(String(Game.carry.get(peer, "")))[0]) == "feed" or int(Game.inventory.get("feed", 0)) > 0


## Host: use up one sack of feed for the trough at `pos`. False = there was none.
static func take_feed(peer: int, pos: Vector3) -> bool:
	var h := ItemsExt.held(peer)
	if h.size() >= 2 and String(h[0]) == "feed":
		var t := ItemsExt.take_held(peer)
		if not t.is_empty():
			if int(t[1]) > 1:
				ItemsExt.give(peer, "feed", int(t[1]) - 1)
			return true
	if ItemsExt.consume_near(pos, "feed", 1) > 0:
		return true
	if items_live():
		return false
	var g := Defs.parse_goods(String(Game.carry.get(peer, "")))
	if String(g[0]) == "feed":
		Game._set_carry(peer, "" if int(g[1]) <= 1 else "goods:feed:%d" % (int(g[1]) - 1))
		return true
	if int(Game.inventory.get("feed", 0)) > 0:
		Game.inventory["feed"] = int(Game.inventory["feed"]) - 1
		Game._mark("econ")
		return true
	return false


static func has_water(peer: int) -> bool:
	var h := ItemsExt.held(peer)
	if h.size() >= 3 and String(h[0]) == "bucket" and int(h[2]) > 0:
		return true
	return not items_live()


## Host: pour one bucket of water. False = the player has no full bucket.
static func take_water(peer: int) -> bool:
	var h := ItemsExt.held(peer)
	if h.size() >= 3 and String(h[0]) == "bucket" and int(h[2]) > 0:
		var t := ItemsExt.take_held(peer)
		if not t.is_empty():
			ItemsExt.give(peer, "bucket", 1, 0)
			return true
	return not items_live()
