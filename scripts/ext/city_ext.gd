class_name CityExt
extends RefCounted
## Feature seat "city": new downtown: tall buildings, cafes and restaurants that glow at night.
## This file belongs to the city seat. Put the real work in your own new files and call them from here.
## The game calls these functions through scripts/ext/ext.gd (class Ext) - do not edit the shared files.
## Everything here must give the SAME result on every player's PC (no randomness without a fixed seed).
##
## The district is called New Evergreen. The plan (streets, blocks, one row per building) is plain data in
## scripts/ext/city/city_plan.gd; city_build.gd / city_house.gd / city_street.gd / city_props.gd build it.

## false = the game behaves exactly as if this feature did not exist. Set true when it works.
const ON := true


## Ground kept flat and free of forest: Array of Rect2 (x, z, width, depth) in metres.
static func flat_rects() -> Array:
	return CityPlan.flat_rects()


## Extra roads, same rows as MapBuilder.SIDE_ROADS: [[Vector2(x, z), Vector2(x, z)], width, "asphalt" or "dirt"].
## One row = one straight piece; a bend is several rows. They get a road surface and show on the map.
static func roads() -> Array:
	return CityPlan.roads()


## Names on the paper map: rows [name, Vector2(x, z), kind]; kind is one of "town", "fun", "shop", "poi", "xmas".
static func places() -> Array:
	return CityPlan.places()


## Metres added to the ground height at (x, z): hills, river beds, basins. Called very often - keep it cheap.
static func height_offset(_x: float, _z: float) -> float:
	return 0.0


## Build the place. Called once per world, after the base map. root is the World node.
static func build(root: Node3D) -> void:
	CityBuild.build(root)


## Host only. A player asked for something: Game.request("city_<verb>", [args]) arrives here.
## Check every argument (Game._int_arg / Game._str_arg), change your state, then Game.ext_sync("city").
## Return true when the action was yours.
static func handle(_peer: int, _action: String, _args: Array) -> bool:
	return false


## Your host state as plain JSON-safe values (numbers, strings, arrays, dictionaries). It is saved with the
## game and sent to friends who join late.
static func state() -> Dictionary:
	return {}


## Take a state from a save file or from the host. {} means a brand-new game: reset to defaults.
## Never trust it: check every type and range (numbers come back from a save as floats).
static func apply_state(_d: Dictionary) -> void:
	pass


## Rule checks for the unit tests: a list of failure texts, empty = all good.
static func selftest() -> Array:
	return CityPlan.selftest()


## Screenshot helper: `--shot ext_city` (or ext_city_anything) lands here. main is scenes/main.gd;
## call main._save_shot("name") to save shots/ext_city..._name.png, then main.get_tree().quit().
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await main.get_tree().process_frame
	if mode == "city_test":
		var fails := selftest()
		fails.append_array(await CitySeat.selftest(player))
		fails.append_array(await CityCheck.drive_test(player))
		if fails.is_empty():
			print("[city] SELFTEST PASS")
		else:
			for f: String in fails:
				print("[city] SELFTEST FAIL: ", f)
		main.get_tree().quit()
		return
	await CityShots.run(mode, main, player)
	main.get_tree().quit()
