class_name CozyExt
extends RefCounted
## Feature seat "cozy" (interiors seat, branch full/interiors): "you can go into every building" and cozy homes
## (docs/full/GAME_DESIGN.md 11.4 / 11.5, brief decision 4).
##   - every ordinary building of the new map opens into a furnished room (scripts/ext/cozy/cozy_world.gd doors,
##     cozy_rooms.gd the rooms: small house, big house, flat, office, shop by its trade, workshop by its trade)
##   - furniture as physical items you buy at Hearth & Home, carry home and place anywhere; E uses them (sit, sleep,
##     stove, lamp, cook, storage, radio ...) - cozy_furn.gd; the store front and showroom - cozy_store.gd
##   - comfort: cozy points of the furniture around a bed give Well rested
## Request names start with "cozy_"; picture tours `--shot ext_cozy...` (cozy_shots.gd).

## false = the game behaves exactly as if this feature did not exist.
const ON := true


static func flat_rects() -> Array:
	return []


static func roads() -> Array:
	return []


static func places() -> Array:
	return []


static func height_offset(_x: float, _z: float) -> float:
	return 0.0


static func build(root: Node3D) -> void:
	CozyFurn.register()
	var w := CozyWorld.new()
	root.add_child(w)


## Host only. Request names start with "cozy_". true = handled.
static func handle(peer: int, action: String, args: Array) -> bool:
	CozyFurn.register()
	match action:
		"cozy_toggle":
			CozyFurn.toggle(peer, Game._int_arg(args, 0, 1, 0x7FFFFFFF))
		"cozy_cook":
			CozyFurn.cook(peer, Game._int_arg(args, 0, 1, 0x7FFFFFFF))
		"cozy_buy":
			CozyFurn.buy(peer, Game._str_arg(args, 0), Game._int_arg(args, 1, 0, 2))
		"cozy_snack":
			CozyWorld.snack(peer)
	return true


## Nothing of our own to save: placed furniture is item rows (the items seat saves them, lamps in their data).
static func state() -> Dictionary:
	return {}


static func apply_state(_d: Dictionary) -> void:
	CozyFurn.register()


## Rule checks for the unit tests: a list of failure texts, empty = all passed.
static func selftest() -> Array:
	var fails: Array = []
	for id: String in CozyFurn.KINDS:
		if CozyFurn.price(id) <= 0:
			fails.append("cozy: %s has no price" % id)
		if not ResourceLoader.exists(CozyFurn.model_path(id)):
			fails.append("cozy: %s has no model" % id)
	# the kinds carry bound static methods (no lambdas: those segfault the exit from the static kind table)
	CozyFurn.register()
	var bed := ItemsDefs.row("f_bed")
	if not (bed.get("prompt") is Callable) or not (bed.prompt as Callable).is_valid() or String((bed.prompt as Callable).call(null, [0, "f_bed", 1, 0.0, 0.0, 0.0, 0.0, "", 0])) != "":
		fails.append("cozy: the bed's E line callable does not work")
	for s: Array in CozyStore.SHOW:
		if not CozyFurn.KINDS.has(String(s[0])):
			fails.append("cozy: the showroom sells an unknown piece %s" % String(s[0]))
	for i: int in [0, 1, 31, 32, 33, 700]:
		if CozyWorld.slot_of(CozyWorld.slot_pos(i) + Vector3(3.0, 1.0, -4.0)) != i:
			fails.append("cozy: slot %d does not find itself" % i)
	if CozyWorld.slot_of(Vector3(300, 2, 300)) != -1 or CozyWorld.inside(StoreInteriors.ORIGIN):
		fails.append("cozy: a point in the world counts as inside a room")
	for t: String in ["bakery", "bookshop", "florist", "garage", "antiques", "noodle bar", "nonsense"]:
		if CozyRooms.shop_theme(t) == "":
			fails.append("cozy: no shelf theme for %s" % t)
	# every family builds a furnished room with seats, the same one twice from the same number
	for fam: String in ["small house", "big house", "flat", "office", "shop", "workshop", "furniture", "lobby"]:
		var r := CozyRooms.build(fam, 1234, {"shop_kind": "bakery", "shop_name": "Test Bakery"})
		var r2 := CozyRooms.build(fam, 1234, {"shop_kind": "bakery", "shop_name": "Test Bakery"})
		if int(r.get_meta("models", 0)) < (3 if fam in ["shop", "furniture", "office", "workshop"] else 8) and not (fam in ["furniture", "lobby"]):
			fails.append("cozy: a %s room has only %d pieces" % [fam, int(r.get_meta("models", 0))])
		if r.get_child_count() != r2.get_child_count():
			fails.append("cozy: a %s room is not the same twice" % fam)
		r.free()
		r2.free()
	return fails


## `--shot ext_cozy...`: picture tours and two-PC checks (scripts/ext/cozy/cozy_shots.gd).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await CozyShots.run(mode, main, player)
