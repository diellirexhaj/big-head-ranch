class_name OrdersExt
extends RefCounted
## Feature seat "orders": the shops' buying doors ("sell the whole load"), the receipt, the Prices page data,
## the order board at the post office, specials, market day, ranch stars (docs/full/GAME_DESIGN.md, sections
## 10.1 and 15). Prices and best shops: Defs.ITEMS and Defs.FULL_BEST_SHOP.
## Built by the social seat: scripts/ext/orders/ (OrdersData = prices, specials, the Prices page rows, the
## orders of a morning; OrdersNet = the buying doors, the board, the host's sales; OrdersUi = receipt and board
## page). It calls ItemsExt.sell_from() and StoryExt.note("sold" / "order_done", ...).
## Other seats may call: OrdersExt.prices() (the Prices page rows), OrdersExt.receipt(peer, shop, goods, pay)
## (show the paper receipt of a sale they made, e.g. the hunt seat's butcher door), OrdersExt.made_kind(kind).
## Request names of this seat start with "orders_"; picture tours with "ext_orders".

## false = the game behaves exactly as if this feature did not exist.
const ON := true
const STATE_V := 1
const MAX_ROWS := 12

## Every PC (sent by the host): the board's orders and the ranch's selling record.
static var rows: Array = []              # [{id, who, wants{kind: n}, got{kind: n}, pay, by_day, state, big?}]
static var next_id := 1
static var day := 0                      # the morning the board was last pinned
static var made: Array = []              # kinds the ranch has made or sold (orders only ask for these)
static var filled := 0
static var sold_total := 0               # cents earned at doors and the board


static func flat_rects() -> Array:
	return []


static func roads() -> Array:
	return []


static func places() -> Array:
	return []


static func height_offset(_x: float, _z: float) -> float:
	return 0.0


static func build(root: Node3D) -> void:
	# the doors and the board stand on the new map (a stand-in door and board by the ranch in the test yard);
	# today's map keeps its shop panels: it is replaced this afternoon
	if MapPlan.on():
		OrdersNet.new().setup(root)
		OrdersHonestCut.build(root)


## Host only. Request names start with "orders_". true = handled.
static func handle(peer: int, action: String, args: Array) -> bool:
	var net := OrdersNet.inst
	if net == null or not is_instance_valid(net):
		return action.begins_with("orders_")
	match action:
		"orders_sell":
			if args.size() == 1 and (args[0] is int or args[0] is float):
				net.host_sell(peer, int(args[0]))
			return true
		"orders_deliver":
			if args.size() == 1 and (args[0] is int or args[0] is float):
				net.host_deliver(peer, int(args[0]))
			return true
	return false


## The Prices page (any PC): [{kind, name, price, shops, best, special}].
static func prices() -> Array:
	return OrdersData.price_rows(Game.day)


## Host: another seat sold goods (e.g. the butcher's door): show its paper receipt to the seller.
## goods {kind: units}; pay = cents paid. Also counts the kinds as made.
## units {kind: cents} = the shop's own unit prices (else the best-shop price); special = the kind paid 1.5 times.
static func receipt(peer: int, shop: String, goods: Dictionary, pay: int, units: Dictionary = {}, special: String = "") -> void:
	var lines: Array = []
	for k: Variant in goods:
		made_kind(String(k))
		var n := int(goods[k])
		var unit := int(units.get(k, OrdersData.base_price(String(k), "")))
		lines.append([OrdersData.goods_text({k: n}), unit, unit * n, String(k) == special])
	sold_total += pay
	Game.ext_sync("orders")
	if OrdersNet.inst and is_instance_valid(OrdersNet.inst):
		OrdersNet.inst.send_receipt(peer, shop, lines, pay, "Paid into the ranch wallet. Thank you!")


## Host: the ranch has made / sold this kind (orders may ask for it from the next morning).
static func made_kind(kind: String) -> void:
	var k := kind.substr(2) if kind.begins_with("c:") else kind
	if Defs.ITEMS.has(k) and Defs.FULL_BEST_SHOP.has(k) and not made.has(k):
		made.append(k)


static func row_of(id: int) -> Dictionary:
	for r: Variant in rows:
		if int((r as Dictionary).get("id", -1)) == id:
			return r
	return {}


## Host, every two seconds: a new morning pins new orders; late ones come down (what was delivered for them
## is paid at the shop price: nobody is punished).
static func host_morning() -> void:
	if Game.day == day:
		return
	day = Game.day
	# what the ranch has: storage and things lying around count as made
	for k: Variant in Game.inventory:
		if int(Game.inventory[k]) > 0:
			made_kind(String(k))
	for k2: Variant in ItemsExt.by_kind:
		made_kind(String(k2))
	var keep: Array = []
	var paid := 0
	var big_open := false
	for r: Variant in rows:
		var row := r as Dictionary
		if String(row.get("state", "")) != "open":
			continue
		if int(row.get("by_day", 0)) < day:
			var got: Dictionary = row.get("got", {})
			for k3: Variant in got:
				paid += OrdersData.best_price(String(k3), day) * int(got[k3])
			continue
		if bool(row.get("big", false)):
			big_open = true
		keep.append(row)
	if paid > 0:
		Game.wallet += paid
		Game._mark("econ")
		Game._announce("A late order came down from the board. The post office paid %s for what was delivered." % Defs.money(paid))
	var fresh := OrdersData.make_orders(day, made, next_id, day % OrdersData.BIG_EVERY == 1 and not big_open)
	next_id += OrdersData.ORDERS_A_DAY + 1
	for o: Variant in fresh:
		if keep.size() < MAX_ROWS:
			keep.append(o)
	rows = keep
	if not fresh.is_empty():
		print("[orders] day %d: %d new orders (%d on the board)" % [day, fresh.size(), rows.size()])
	Game.ext_sync("orders")


## Saved and sent to late joiners.
static func state() -> Dictionary:
	return {"v": STATE_V, "day": day, "rows": rows.duplicate(true), "next": next_id, "made": made.duplicate(), "filled": filled, "sold": sold_total}


## Take a state from a save file or from the host. {} means a brand-new game: reset to defaults.
static func apply_state(d: Dictionary) -> void:
	rows = []
	made = []
	next_id = 1
	day = 0
	filled = 0
	sold_total = 0
	if d.is_empty():
		return
	day = int(d.get("day", 0))
	next_id = maxi(1, int(d.get("next", 1)))
	filled = maxi(0, int(d.get("filled", 0)))
	sold_total = maxi(0, int(d.get("sold", 0)))
	var mk: Variant = d.get("made", [])
	if mk is Array:
		for k: Variant in mk:
			if k is String and Defs.ITEMS.has(k) and not made.has(k):
				made.append(String(k))
	var rs: Variant = d.get("rows", [])
	if rs is Array:
		for r: Variant in rs:
			var c := _clean_row(r)
			if not c.is_empty() and rows.size() < MAX_ROWS:
				rows.append(c)


static func _clean_goods(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k: Variant in v:
			if k is String and Defs.ITEMS.has(k):
				out[String(k)] = clampi(int(v[k]), 0, 999)
	return out


## An order from a save or the host, with only what the board understands (JSON turns ints into floats).
static func _clean_row(r: Variant) -> Dictionary:
	if not (r is Dictionary):
		return {}
	var d: Dictionary = r
	var wants := _clean_goods(d.get("wants", {}))
	if wants.is_empty():
		return {}
	var st := String(d.get("state", "open"))
	if not (st in ["open", "done"]):
		return {}
	var out := {"id": int(d.get("id", 0)), "who": str(d.get("who", "")).left(60), "wants": wants, "got": _clean_goods(d.get("got", {})),
		"pay": clampi(int(d.get("pay", 0)), 0, 1000000), "by_day": int(d.get("by_day", 0)), "state": st}
	if bool(d.get("big", false)):
		out["big"] = true
	return out


## Rule checks for the unit tests: a list of failure texts, empty = all passed.
static func selftest() -> Array:
	var bad := OrdersData.selftest()
	var c := _clean_row({"id": 4.0, "who": "Juniper", "wants": {"egg": 12.0, "nope": 3}, "got": {"egg": 5.0}, "pay": 13000.0, "by_day": 3.0, "state": "open"})
	if c.is_empty() or (c.wants as Dictionary) != {"egg": 12} or int((c.got as Dictionary).get("egg", 0)) != 5 or int(c.id) != 4:
		bad.append("orders: an order must survive the trip through JSON")
	if not _clean_row({"wants": {"nope": 1}}).is_empty() or not _clean_row({"wants": {"egg": 1}, "state": "x"}).is_empty():
		bad.append("orders: an order the board does not understand is dropped")
	# The Honest Cut's door (hunt seat) pays the butcher's special of the day
	var sk := String(OrdersData.specials(9).get("butcher", ""))
	if sk == "" or HuntTable.unit_price(sk, 9) != int(round(HuntDefs.butcher_price(sk) * OrdersData.SPECIAL)) or HuntTable.unit_price(sk) != HuntDefs.butcher_price(sk):
		bad.append("orders: the butcher's door pays its special 1.5 times")
	return bad


## `--shot ext_orders_sell`: a pickup load sold at a buying door, the receipt, the board (pictures).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await OrdersShots.run(mode, main, player)
