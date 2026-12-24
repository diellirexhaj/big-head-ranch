class_name MoneyMarket
extends RefCounted
## The Ranch Goods Stall on the town plaza (next to Snowcap Savings): the ranch puts crops, eggs, milk, wool
## and fish from the shared storage on the stall with a price, townsfolk buy them between 8:00 and 20:00
## (faster at a fair price, slower when dear), the money lands in the ranch wallet, and whatever is left
## goes back to the storage at closing time. Host decides everything; the rows are part of the money state.
## No randomness: sales come from a steady "interest" counter per row, so every run gives the same result.

const NAME := "Ranch Goods Stall"
const SPOT := Vector2(150.0, 58.5)      # middle of the stall (x, z); it faces east onto the plaza like the bank
const LOT := Rect2(144.0, 54.0, 12.0, 9.0)


## --- rh1 seat --- the middle of the stall in the world: today's SPOT, and on the new map the same place beside the
## town square, which stands on the plan's Old Town Plaza (MapBuilder.PLAZA; the plan lists the stall there).
static func stall_world() -> Vector3:
	var p := Vector3(SPOT.x, 0.0, SPOT.y)
	if MapPlan.on() and MapBuilder.PLAZA != MapBuilder.PLAZA_TODAY:
		p += MapBuilder.PLAZA - MapBuilder.PLAZA_TODAY
	return p


## --- rh1 seat --- the way the stall's counter looks (east, at the square, on both maps).
static func stall_out() -> Vector3:
	return Basis(Vector3.UP, MoneyExt.FACE_YAW) * Vector3(0, 0, 1)
const NEAR := 9.0
const MAX_ROWS := 6
const MAX_QTY := 99
const PCT_MIN := 70
const PCT_MAX := 150
const OPEN_MIN := 8 * 60       # 08:00
const CLOSE_MIN := 20 * 60     # 20:00
const PER_HOUR := 2            # units of one good sold per hour at the fair price
const CATCH_UP := 1440         # most game minutes worked through at once

## Rows on the stall: [item, qty, pct, progress (1/1000 of a unit)]. Saved and sent with the money state.
static var rows: Array = []
static var sold_today := 0        # cents taken today (shown on the card)
static var sold_day := 0
static var last_min := -1         # host: the last game minute that was worked through
## host only, not saved: what to tell everyone in the next hourly note
static var _note_items: Dictionary = {}
static var _note_cents := 0
static var _note_min := 0


## Everything the stall takes: produce and fish with a sell price (no junk).
static func goods() -> Array:
	var out: Array = []
	for id: String in Defs.ITEMS:
		var it: Dictionary = Defs.ITEMS[id]
		if String(it.get("kind", "")) in ["produce", "fish"] and int(it.get("sell", 0)) >= 100:
			out.append(id)
	return out


static func base_price(item: String) -> int:
	return int((Defs.ITEMS.get(item, {}) as Dictionary).get("sell", 0))


static func unit_price(item: String, pct: int) -> int:
	return base_price(item) * clampi(pct, PCT_MIN, PCT_MAX) / 100


## How keen the townsfolk are, in percent: 150 at the cheapest price, 100 at the fair price, 17 at the dearest.
static func demand(pct: int) -> int:
	return clampi((160 - clampi(pct, PCT_MIN, PCT_MAX)) * 100 / 60, 15, 150)


## Progress per open game minute, in 1/1000 of a unit.
static func step(pct: int) -> int:
	return PER_HOUR * demand(pct) * 10 / 60


static func per_hour_text(pct: int) -> String:
	return "about %.1f an hour" % (float(step(pct)) * 60.0 / 1000.0)


static func find_row(item: String) -> int:
	for i in rows.size():
		if String(rows[i][0]) == item:
			return i
	return -1


# ------------------------------------------------------------------------------ rules (pure, tested)
## Put qty of item from the inventory dict onto the stall rows. "" = done, otherwise why not.
static func rule_put(inv: Dictionary, stall: Array, item: String, qty: int) -> String:
	if not goods().has(item):
		return "The stall does not sell that."
	if qty < 1 or qty > MAX_QTY:
		return "That is not an amount."
	if int(inv.get(item, 0)) < qty:
		return "The ranch storage does not hold %s." % Defs.count_text(item, qty)
	var at := -1
	for i in stall.size():
		if String(stall[i][0]) == item:
			at = i
	if at < 0 and stall.size() >= MAX_ROWS:
		return "The stall is full - %d kinds of goods at most." % MAX_ROWS
	if at >= 0 and int(stall[at][1]) + qty > MAX_QTY:
		return "That would not fit on the stall (%d at most)." % MAX_QTY
	inv[item] = int(inv[item]) - qty
	if at < 0:
		stall.append([item, qty, 100, 0])
	else:
		stall[at][1] = int(stall[at][1]) + qty
	return ""


## Take a whole row back into the inventory.
static func rule_take(inv: Dictionary, stall: Array, item: String) -> String:
	for i in stall.size():
		if String(stall[i][0]) == item:
			inv[item] = int(inv.get(item, 0)) + int(stall[i][1])
			stall.remove_at(i)
			return ""
	return "That is not on the stall."


static func rule_price(stall: Array, item: String, pct: int) -> String:
	if pct < PCT_MIN or pct > PCT_MAX:
		return "That price is not allowed."
	for r: Array in stall:
		if String(r[0]) == item:
			r[2] = pct
			return ""
	return "That is not on the stall."


## One open minute: every row moves on; a row whose counter passes 1000 sells one unit. Returns
## the sales as rows [item, cents].
static func rule_minute(stall: Array) -> Array:
	var sales: Array = []
	for r: Array in stall:
		if int(r[1]) <= 0:
			continue
		r[3] = int(r[3]) + step(int(r[2]))
		while int(r[3]) >= 1000 and int(r[1]) > 0:
			r[3] = int(r[3]) - 1000
			r[1] = int(r[1]) - 1
			sales.append([String(r[0]), unit_price(String(r[0]), int(r[2]))])
	return sales


## Closing time: every row goes back into the inventory. Returns how many units came back.
static func rule_close(inv: Dictionary, stall: Array) -> int:
	var n := 0
	for r: Array in stall:
		if int(r[1]) > 0:
			inv[String(r[0])] = int(inv.get(String(r[0]), 0)) + int(r[1])
			n += int(r[1])
	stall.clear()
	return n


# ------------------------------------------------------------------------------ host
static func handle(peer: int, action: String, args: Array) -> bool:
	if not action in ["money_stall_put", "money_stall_take", "money_stall_price"]:
		return false
	var list := goods()
	var gi := Game._int_arg(args, 0, 0, list.size() - 1)
	if gi < 0:
		return true
	var item: String = list[gi]
	var p := Game._player_node(peer)
	var sw := stall_world()   # --- rh1 seat --- the stall on either map
	if p == null or Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(sw.x, sw.z)) > NEAR:
		Game._toast_to(peer, "Walk up to the %s first." % NAME)
		return true
	var why := ""
	match action:
		"money_stall_put":
			var qty := Game._int_arg(args, 1, 1, MAX_QTY)
			if qty < 1:
				return true
			if not open_now():
				why = "The stall is closed until 8:00 - townsfolk only shop in the daytime."
			else:
				why = rule_put(Game.inventory, rows, item, qty)
				if why == "":
					Game._toast_to(peer, "Put %s on the stall." % Defs.count_text(item, qty))
		"money_stall_take":
			why = rule_take(Game.inventory, rows, item)
			if why == "":
				Game._toast_to(peer, "%s went back to the ranch storage." % Defs.plural_name(item).capitalize())
		"money_stall_price":
			var pct := Game._int_arg(args, 1, PCT_MIN, PCT_MAX)
			why = rule_price(rows, item, pct)
	if why != "":
		Game._toast_to(peer, why)
		return true
	Game._mark("econ")
	Game.ext_sync("money")
	return true


static func minute_of_day() -> int:
	return int(Game.minutes) % 1440


static func open_now() -> bool:
	var m := minute_of_day()
	return m >= OPEN_MIN and m < CLOSE_MIN


## Host, about once a second: work through the game minutes that passed.
static func host_tick() -> void:
	var now := int(Game.abs_hours() * 60.0)
	if last_min < 0 or now < last_min:
		last_min = now
		return
	var n := mini(now - last_min, CATCH_UP)
	last_min = now
	if Game.day != sold_day:
		sold_day = Game.day
		sold_today = 0
	if n <= 0 or rows.is_empty():
		return
	var changed := false
	var cents := 0
	for i in n:
		var m := (now - n + 1 + i) % 1440
		if rows.is_empty():
			break
		if m < OPEN_MIN or m >= CLOSE_MIN:
			# closing time (or a stall found full at night): everything goes back to the storage
			var back := rule_close(Game.inventory, rows)
			changed = true
			if back > 0:
				Game._announce("The %s closed for the night: %s went back to the ranch storage." % [NAME, "1 unsold thing" if back == 1 else "%d unsold things" % back])
			break
		for s: Array in rule_minute(rows):
			cents += int(s[1])
			_note_items[s[0]] = int(_note_items.get(s[0], 0)) + 1
			changed = true
	# rows that sold out leave the stall
	for i in range(rows.size() - 1, -1, -1):
		if int(rows[i][1]) <= 0:
			rows.remove_at(i)
			changed = true
	if cents > 0:
		Game.wallet += cents
		sold_today += cents
		_note_cents += cents
	if changed:
		Game._mark("econ")
		Game.ext_sync("money")
	# one calm note an hour (or when the stall empties) instead of a toast per egg
	_note_min += n
	if _note_cents > 0 and (_note_min >= 60 or rows.is_empty()):
		var parts: Array = []
		for it: String in _note_items:
			parts.append(Defs.count_text(it, int(_note_items[it])))
		Game._announce("%s sold %s: +%s" % [NAME, ", ".join(parts), Defs.money(_note_cents)])
		_note_items.clear()
		_note_cents = 0
		_note_min = 0
	elif _note_min >= 60:
		_note_min = 0


# ------------------------------------------------------------------------------ state
static func state() -> Dictionary:
	return {"r": rows, "t": sold_today, "td": sold_day, "lm": last_min}


static func apply_state(d: Dictionary) -> void:
	rows = []
	var list := goods()
	var r: Variant = d.get("r", [])
	if r is Array:
		for row: Variant in r:
			if not (row is Array) or (row as Array).size() != 4 or not (row[0] is String) or not list.has(String(row[0])):
				continue
			if rows.size() >= MAX_ROWS or find_row(String(row[0])) >= 0:
				continue
			var q := clampi(MoneyExt._num(row[1]), 0, MAX_QTY)
			if q <= 0:
				continue
			rows.append([String(row[0]), q, clampi(MoneyExt._num(row[2]), PCT_MIN, PCT_MAX), clampi(MoneyExt._num(row[3]), 0, 999)])
	sold_today = clampi(MoneyExt._num(d.get("t", 0)), 0, 100000000)
	sold_day = clampi(MoneyExt._num(d.get("td", 0)), 0, 1000000)
	last_min = clampi(MoneyExt._num(d.get("lm", -1)), -1, 2000000000)
	if not d.has("lm"):
		last_min = -1


static func selftest() -> Array:
	var f: Array = []
	if not goods().has("egg") or goods().has("junk_boot") or goods().has("feed"):
		f.append("market: wrong goods list")
	if demand(100) != 100 or demand(PCT_MIN) <= demand(100) or demand(PCT_MAX) >= demand(100) or demand(1000) != demand(PCT_MAX):
		f.append("market: demand curve wrong")
	if unit_price("egg", 100) != 800 or unit_price("egg", 150) != 1200 or unit_price("egg", 10) != 560:
		f.append("market: prices wrong")
	var inv := {"egg": 10, "milk": 3}
	var st: Array = []
	if rule_put(inv, st, "egg", 11) == "" or rule_put(inv, st, "egg", 0) == "" or rule_put(inv, st, "feed", 1) == "" or rule_put(inv, st, "egg", -3) == "":
		f.append("market: a bad put was accepted")
	if rule_put(inv, st, "egg", 6) != "" or int(inv.egg) != 4 or st.size() != 1 or int(st[0][1]) != 6:
		f.append("market: put wrong")
	if rule_put(inv, st, "egg", 4) != "" or int(inv.egg) != 0 or int(st[0][1]) != 10:
		f.append("market: second put wrong")
	if rule_put(inv, st, "egg", 1) == "":
		f.append("market: put more than the storage holds")
	if rule_price(st, "egg", 69) == "" or rule_price(st, "egg", 151) == "" or rule_price(st, "milk", 100) == "":
		f.append("market: a bad price was accepted")
	rule_price(st, "egg", 100)
	# a fair price sells 2 an hour; nothing is made or lost: units sold + units back = units put
	var sold := 0
	var cents := 0
	for m in 60:
		for s: Array in rule_minute(st):
			sold += 1
			cents += int(s[1])
	if sold != 1 and sold != 2:
		f.append("market: fair price sold %d in an hour" % sold)
	if cents != sold * 800:
		f.append("market: sales money wrong")
	var back := rule_close(inv, st)
	if sold + back != 10 or int(inv.egg) != back or not st.is_empty():
		f.append("market: goods made or lost (%d sold, %d back)" % [sold, back])
	# dear goods sell slower than cheap goods
	var cheap: Array = [["milk", 50, PCT_MIN, 0]]
	var dear: Array = [["milk", 50, PCT_MAX, 0]]
	var nc := 0
	var nd := 0
	for m in 600:
		nc += rule_minute(cheap).size()
		nd += rule_minute(dear).size()
	if nc <= nd * 3:
		f.append("market: cheap %d vs dear %d" % [nc, nd])
	if rule_take(inv, cheap, "egg") == "" or rule_take(inv, cheap, "milk") != "" or not cheap.is_empty():
		f.append("market: take back wrong")
	# bad saved state is cleaned
	var keep := state()
	apply_state({"r": [["egg", 5, 999, 5000], ["egg", 3, 100, 0], ["gold_bar", 9, 100, 0], ["milk", -4, 100, 0], [1, 2], "x"]})
	if rows.size() != 1 or int(rows[0][2]) != PCT_MAX or int(rows[0][3]) != 999:
		f.append("market: bad state not cleaned (%s)" % str(rows))
	apply_state(keep)
	return f
