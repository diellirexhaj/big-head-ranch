class_name OrdersData
extends RefCounted
## Orders and selling (docs/full/GAME_DESIGN.md sections 10.1 and 15), the pure part: what each shop's buying
## door takes and pays, the day's specials, the Prices page rows, and the order board's orders. No state here:
## everything is worked out from the day number and the lists given in, so every PC gets the same answer.

const SPECIAL := 1.5                 # Defs.FULL_SPECIAL
const ORDER_MIN := 1.25              # an order pays this much over the shop price ...
const ORDER_MAX := 1.5               # ... up to this
const ORDERS_A_DAY := 3
const BIG_EVERY := 7                 # one big weekly order (several products)

## Buying places of the new map (MapPlan place id -> shop id of Defs.FULL_BEST_SHOP / Defs.SHOPS).
## The butcher's door belongs to the hunt seat (HuntTable), the livestock market's to the farm seat.
const PLACE_SHOP := {"market": "market", "diner": "diner", "general": "general", "clothes": "clothes",
	"hardware": "hardware", "outfitters": "outfitters", "lumber": "mill", "toys": "toys", "bank": "bank"}

## The people who post orders (all names our own). likes: what they ask for first.
const PEOPLE := [
	["Juniper at the diner", ["egg", "duck_egg", "stew", "potato", "milk"]],
	["Roz at The Honest Cut", ["meat_beef", "meat_pork", "meat_venison", "meat_mutton", "meat_goat", "bird_hen"]],
	["Mrs. Finch", ["cheese", "goat_cheese", "honey", "duck_egg"]],
	["Olaf at the mill", ["log", "firewood", "wood"]],
	["The Hendersons, 14 Cinnamon Lane", ["egg", "milk", "carrot", "cabbage", "potato"]],
	["Pip at the toy shop", ["wool", "antique", "honey"]],
	["The school kitchen, Maple Hill", ["milk", "carrot", "potato", "egg", "cabbage"]],
	["The Hollow Note cave bar", ["cheese", "smoked_pork", "smoked_beef", "smoked_venison"]],
	["Ada at 3 Birch Row", ["wool", "goat_milk", "honey", "cheese"]],
]


## What each buying door takes, in words (signs and prompts).
const BLURB := {"market": "eggs, milk, cheese, vegetables, fish", "diner": "eggs, milk, potatoes, fish, stew",
	"general": "wheat, wool, honey, antiques", "clothes": "wool", "hardware": "stone, scrap, metal",
	"outfitters": "hides, pelts, antlers", "mill": "logs, planks, firewood", "toys": "antiques", "bank": "old coins",
	"butcher": "cuts, quarters, birds, hides"}


static func blurb(shop: String) -> String:
	if BLURB.has(shop):
		return String(BLURB[shop])
	var names: Array = []
	for k: String in buys(shop):
		if names.size() < 4:
			names.append(Defs.plural_name(k).to_lower())
	return ", ".join(names)


static func shop_name(shop: String) -> String:
	if Defs.SHOPS.has(shop):
		return String((Defs.SHOPS[shop] as Dictionary).get("name", shop))
	if Defs.FULL_SHOPS.has(shop):
		return String((Defs.FULL_SHOPS[shop] as Dictionary).get("name", shop))
	return shop.capitalize()


## Every product kind a shop's buying door takes: its best-shop products plus what it bought before.
static func buys(shop: String) -> Array:
	var out: Array = []
	for k: String in Defs.FULL_BEST_SHOP:
		if (Defs.FULL_BEST_SHOP[k] as Array).has(shop) and Defs.ITEMS.has(k):
			out.append(k)
	if Defs.SHOPS.has(shop):
		for k: Variant in (Defs.SHOPS[shop] as Dictionary).get("buys", []):
			if Defs.ITEMS.has(String(k)) and not out.has(String(k)):
				out.append(String(k))
	return out


## The shop's base price for one unit (cents, before the special).
static func base_price(kind: String, shop: String) -> int:
	if not Defs.ITEMS.has(kind):
		return 0
	var sell := int((Defs.ITEMS[kind] as Dictionary).get("sell", 0))
	var best: Array = Defs.FULL_BEST_SHOP.get(kind, [])
	if best.has(shop) or shop == "":
		return sell
	var k := float((Defs.SHOPS.get(shop, {}) as Dictionary).get("price", 1.0))
	return int(round(sell * k))


## The two specials of a day: {shop: kind}. The diner and the butcher each pay 1.5 times for one product.
static func specials(day: int) -> Dictionary:
	var out := {}
	for shop: String in ["diner", "butcher"]:
		var list := buys(shop)
		list.sort()
		if list.is_empty():
			continue
		var h := absi(hash(str(day * 7919 + (1 if shop == "diner" else 2))))
		out[shop] = list[h % list.size()]
	return out


## Market day: every seventh day two products pay double at every buying door (named the day before).
static func market_kinds(day: int) -> Array:
	if day <= 0 or day % 7 != 0:
		return []
	var all: Array = []
	for k: String in Defs.FULL_BEST_SHOP:
		if Defs.ITEMS.has(k) and String((Defs.ITEMS[k] as Dictionary).get("kind", "")) in ["produce", "product", "meat"]:
			all.append(k)
	all.sort()
	var h := absi(hash(str(day * 104729)))
	var a: String = all[h % all.size()]
	var b: String = all[(h / 7 + 1 + all.find(a)) % all.size()]
	return [a, b] if a != b else [a]


## Price at a shop today (cents).
static func price(kind: String, shop: String, day: int) -> int:
	var p := base_price(kind, shop)
	if String(specials(day).get(shop, "")) == kind:
		p = int(round(p * SPECIAL))
	if market_kinds(day).has(kind):
		p *= 2
	return p


## The Prices page: one row per product that some shop buys. Any PC.
## [{kind, name, price, shops: [names], best: [shop ids], special: bool}] sorted by name.
static func price_rows(day: int) -> Array:
	var sp := specials(day)
	var out: Array = []
	for k: String in Defs.FULL_BEST_SHOP:
		if not Defs.ITEMS.has(k):
			continue
		var best: Array = Defs.FULL_BEST_SHOP[k]
		var names: Array = []
		var top := 0
		var special := false
		for s: Variant in best:
			names.append(shop_name(String(s)))
			top = maxi(top, price(k, String(s), day))
			if String(sp.get(String(s), "")) == k:
				special = true
		out.append({"kind": k, "name": Defs.item_name(k), "price": top, "shops": names, "best": best.duplicate(), "special": special})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a.name) < String(b.name))
	return out


## The best price anywhere for a kind (the post office pays this for what an order does not need).
static func best_price(kind: String, day: int) -> int:
	var top := base_price(kind, "")
	for s: Variant in Defs.FULL_BEST_SHOP.get(kind, []):
		top = maxi(top, price(kind, String(s), day))
	return top


## The orders of a morning. made = kinds the ranch has made or sold (never an order for something it has not
## made yet). big = also the weekly big order. Returns rows {id, who, wants{kind: n}, got{}, pay, by_day, state}.
static func make_orders(day: int, made: Array, next_id: int, big: bool) -> Array:
	var kinds: Array = []
	for k: Variant in made:
		if Defs.ITEMS.has(String(k)) and Defs.FULL_BEST_SHOP.has(String(k)) and not kinds.has(String(k)):
			kinds.append(String(k))
	kinds.sort()
	var out: Array = []
	if kinds.is_empty():
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(day) + "|" + ",".join(kinds))
	var used := {}
	for i in ORDERS_A_DAY:
		var k: String = kinds[rng.randi() % kinds.size()]
		if used.has(k) and used.size() < kinds.size():
			for k2: String in kinds:
				if not used.has(k2):
					k = k2
					break
		used[k] = true
		var unit := maxi(100, best_price(k, day))
		var n := clampi(int(round(rng.randf_range(80.0, 260.0) * 100.0 / float(unit))), 2, 30)
		var pay := _round5(int(unit * n * rng.randf_range(ORDER_MIN, ORDER_MAX)))
		out.append({"id": next_id + i, "who": _who(k, rng), "wants": {k: n}, "got": {}, "pay": pay, "by_day": day + 2, "state": "open"})
	if big and kinds.size() >= 1:
		var wants := {}
		var value := 0
		var pick := kinds.duplicate()
		for j in mini(3, pick.size()):
			var k3: String = pick[rng.randi() % pick.size()]
			pick.erase(k3)
			var unit3 := maxi(100, best_price(k3, day))
			var n3 := clampi(int(round(rng.randf_range(300.0, 900.0) * 100.0 / float(unit3))), 4, 60)
			wants[k3] = n3
			value += unit3 * n3
		var pay3 := clampi(_round5(int(value * 1.45)), 80000, 250000)
		out.append({"id": next_id + ORDERS_A_DAY, "who": "The Winter Fair committee (weekly order)", "wants": wants, "got": {}, "pay": pay3, "by_day": day + 6, "state": "open", "big": true})
	return out


static func _who(kind: String, rng: RandomNumberGenerator) -> String:
	var fits: Array = []
	for p: Variant in PEOPLE:
		if ((p as Array)[1] as Array).has(kind):
			fits.append(String((p as Array)[0]))
	if fits.is_empty():
		return String((PEOPLE[rng.randi() % PEOPLE.size()] as Array)[0])
	return String(fits[rng.randi() % fits.size()])


static func _round5(cents: int) -> int:
	return maxi(500, int(round(float(cents) / 500.0)) * 500)


## What an order still needs: {kind: n}.
static func missing(row: Dictionary) -> Dictionary:
	var out := {}
	var got: Dictionary = row.get("got", {})
	var wants: Dictionary = row.get("wants", {})
	for k: Variant in wants:
		var left := int(wants[k]) - int(got.get(k, 0))
		if left > 0:
			out[String(k)] = left
	return out


const UNITS := {"milk": ["bottle of milk", "bottles of milk"], "goat_milk": ["bottle of goat milk", "bottles of goat milk"],
	"honey": ["jar of honey", "jars of honey"], "wool": ["bundle of wool", "bundles of wool"], "wheat": ["wheat bundle", "wheat bundles"]}


## "12 eggs, 3 cheese wheels, 6 bottles of milk"
static func goods_text(goods: Dictionary) -> String:
	var parts: Array = []
	for k: Variant in goods:
		var n := int(goods[k])
		var u: Array = UNITS.get(String(k), [])
		var word: String = (String(u[1]) if n != 1 else String(u[0])) if not u.is_empty() else (Defs.plural_name(String(k)) if n != 1 else Defs.item_name(String(k))).to_lower()
		if u.is_empty() and not Defs.ITEMS.has(String(k)):
			parts.append(ItemsDefs.text(String(k), n, 0))   # quarters, carcasses: the items seat's words
			continue
		parts.append("%d %s" % [n, word])
	return ", ".join(parts)


## Rule checks for the unit tests.
static func selftest() -> Array:
	var bad: Array = []
	if not buys("market").has("egg") or not buys("market").has("cheese") or buys("market").has("meat_beef"):
		bad.append("orders: FreshMart buys eggs and cheese, not beef")
	if not buys("mill").has("log") or not buys("general").has("wool"):
		bad.append("orders: the mill buys logs, the general store wool")
	if base_price("egg", "market") != 800 or base_price("cheese", "market") != 9500:
		bad.append("orders: full prices at the best shop (egg $8, cheese $95)")
	var sp := specials(5)
	if not sp.has("diner") or not buys("diner").has(String(sp.diner)):
		bad.append("orders: the diner names a special it buys")
	if specials(5) != specials(5):
		bad.append("orders: specials are the same on every PC")
	var d: String = String(sp.diner)
	if price(d, "diner", 5) != int(round(base_price(d, "diner") * SPECIAL)):
		bad.append("orders: the special pays 1.5 times")
	if make_orders(3, [], 1, true).size() != 0:
		bad.append("orders: no orders before the ranch made anything")
	var o := make_orders(3, ["egg", "milk", "wool"], 10, true)
	if o.size() != ORDERS_A_DAY + 1:
		bad.append("orders: three orders and the weekly one")
	for r: Dictionary in o:
		for k: Variant in r.wants:
			if not ["egg", "milk", "wool"].has(String(k)):
				bad.append("orders: an order for something not made yet (%s)" % k)
		var value := 0
		for k2: Variant in r.wants:
			value += best_price(String(k2), 3) * int(r.wants[k2])
		if not r.get("big", false) and (int(r.pay) < int(value * 1.2) or int(r.pay) > int(value * 1.56) + 500):
			bad.append("orders: an order pays 25 to 50 percent over the shop price (%d for %d)" % [int(r.pay), value])
	if make_orders(3, ["egg", "milk"], 10, false) != make_orders(3, ["milk", "egg"], 10, false):
		bad.append("orders: the same morning gives the same orders")
	if missing({"wants": {"egg": 12}, "got": {"egg": 5}}) != {"egg": 7}:
		bad.append("orders: what an order still needs")
	if market_kinds(7).size() < 1 or not market_kinds(8).is_empty() or price(String(market_kinds(14)[0]), "", 14) != 2 * base_price(String(market_kinds(14)[0]), ""):
		bad.append("orders: market day doubles two products every seventh day")
	if price_rows(1).is_empty():
		bad.append("orders: the Prices page has rows")
	return bad
