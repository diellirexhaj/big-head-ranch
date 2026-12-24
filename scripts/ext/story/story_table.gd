class_name StoryTable
extends RefCounted
## Things the story asks the ranch storage for: the winter table for the Goldpine crate (chapter 6) and Chef
## Juniper's feast (chapter 8). One press at the right place packs it, if the storage has everything; the
## journal shows the list with ticks. Host-decided; any player may press.

const MEAT: Array[String] = ["meat_venison", "meat_boar", "meat_pork", "meat_mutton", "meat_goat", "meat_beef"]
const SMOKED: Array[String] = ["smoked_venison", "smoked_boar", "smoked_pork", "smoked_mutton", "smoked_goat", "smoked_beef"]

## id -> {spot, title, prompt, event [kind, tag], needs [[words, items, n], ...], extras (each adds to the reward)}
const TABLES := {
	"winter_table": {
		"spot": "air_hangar3", "title": "A winter table", "prompt": "E: Pack the Goldpine crate", "event": ["packed", "winter_table"],
		"needs": [["12 eggs", ["egg", "duck_egg"], 12], ["6 milk", ["milk", "goat_milk"], 6], ["8 meat cuts", MEAT, 8],
			["10 vegetables", ["carrot", "potato", "cabbage"], 10], ["1 Christmas tree", ["xmas_tree"], 1]],
		"extras": [["2 cheese wheels", ["cheese", "goat_cheese"], 2], ["2 honey jars", ["honey"], 2], ["6 smoked cuts", SMOKED, 6]],
	},
	"feast": {
		"spot": "hb_square", "title": "Chef Juniper's feast", "prompt": "E: Lay out the feast", "event": ["delivered", "feast"],
		"needs": [["6 eggs", ["egg", "duck_egg"], 6], ["3 milk", ["milk", "goat_milk"], 3], ["4 potatoes", ["potato"], 4],
			["4 carrots", ["carrot"], 4], ["8 meat cuts", MEAT, 8], ["1 Christmas tree", ["xmas_tree"], 1]],
		"extras": [],
	},
}


static func _count(items: Array) -> int:
	var n := 0
	for item: String in items:
		n += int(Game.inventory.get(item, 0))
	return n


## Rows for the journal: [[words, have, need], ...] (extras = the fine things that only add to the reward).
static func rows(id: String, extras: bool = false) -> Array:
	var out: Array = []
	var t: Dictionary = TABLES.get(id, {})
	for row: Array in t.get("extras" if extras else "needs", []):
		out.append([String(row[0]), mini(_count(row[1]), int(row[2])), int(row[2])])
	return out


## What ranch storage still lacks, in words ("5 more eggs"); empty = everything is there.
static func missing(id: String) -> Array:
	var out: Array = []
	for row: Array in rows(id):
		if int(row[1]) < int(row[2]):
			out.append("%d of %s" % [int(row[1]), String(row[0])])
	return out


static func waiting(id: String) -> bool:
	var t: Dictionary = TABLES.get(id, {})
	return not t.is_empty() and StoryState.waiting_for(String(t.event[0]), String(t.event[1]))


static func prompt(id: String) -> String:
	if not waiting(id):
		return ""
	var miss := missing(id)
	if miss.is_empty():
		return String(TABLES[id].prompt)
	return "%s  (ranch storage has only %s)" % [String(TABLES[id].prompt), miss[0]]


static func _take(items: Array, n: int) -> void:
	for item: String in items:
		var have := int(Game.inventory.get(item, 0))
		var use := mini(have, n)
		if use > 0:
			Game.inventory[item] = have - use
			n -= use
		if n <= 0:
			return


## Host: pack it from ranch storage. Returns the words for the player who pressed.
static func pack(id: String, peer: int) -> String:
	if not Net.is_host() or not waiting(id):
		return ""
	var miss := missing(id)
	if not miss.is_empty():
		return "Ranch storage is short: %s." % ", ".join(miss)
	var t: Dictionary = TABLES[id]
	for row: Array in t.needs:
		_take(row[1], int(row[2]))
	var fine := 0
	for row: Array in t.extras:
		if _count(row[1]) >= int(row[2]):
			_take(row[1], int(row[2]))
			fine += 1
	if fine > 0:
		StoryState.flags["fine_extras"] = fine
	Game._mark("econ")
	StoryState.note(String(t.event[0]), String(t.event[1]), 1, peer)
	return "%s is packed%s." % [String(t.title), (", with %d fine extra%s" % [fine, "" if fine == 1 else "s"]) if fine > 0 else ""]


static func selftest() -> Array:
	var bad: Array = []
	for id: String in TABLES:
		var t: Dictionary = TABLES[id]
		if not Spots.IDS.has(String(t.spot)):
			bad.append("story table: '%s' stands at an unknown spot" % id)
		for row: Array in (t.needs as Array) + (t.extras as Array):
			for item: String in row[1]:
				if not Defs.ITEMS.has(item):
					bad.append("story table: '%s' asks for '%s', which is not an item" % [id, item])
	return bad
