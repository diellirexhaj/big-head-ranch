class_name LifeExt
extends RefCounted
## Feature seat "life": daily-life animations: bed, brushing teeth, shower, picking things up.
## This file belongs to the life seat. Put the real work in your own new files and call them from here.
## The game calls these functions through scripts/ext/ext.gd (class Ext) - do not edit the shared files.
## Everything here must give the SAME result on every player's PC (no randomness without a fixed seed).
##
## What it does (scripts/ext/life/life_moves.gd, one LifeMoves node under every Player):
## - "E: Sleep in the camp bed": walk to the nearest free camp bed, sit on its edge, swing the legs up,
##   lie down and pull the quilt up; in the morning the same moves backwards. Ten camp beds stand on the
##   ranch deck, so a full party can sleep. Friends see it through the normal player state.
## - Holding the throw button first scoops up snow (bend down, a ball appears in the hand), then throws.
## - Lifting a crate, harvesting a crop: a short bend-down-and-grab, feet planted.

## false = the game behaves exactly as if this feature did not exist. Set true when it works.
const ON := true

static var _busy: Dictionary = {}   # host: peer -> [kind, spot, start ms]
static var _view: Array = []        # every screen: rows [peer, kind, spot, start time in seconds (own clock)]


## Ground kept flat and free of forest: Array of Rect2 (x, z, width, depth) in metres.
static func flat_rects() -> Array:
	return []


## Extra roads, same rows as MapBuilder.SIDE_ROADS: [[Vector2(x, z), Vector2(x, z)], width, "asphalt" or "dirt"].
## One row = one straight piece; a bend is several rows. They get a road surface and show on the map.
static func roads() -> Array:
	return []


## Names on the paper map: rows [name, Vector2(x, z), kind]; kind is one of "town", "fun", "shop", "poi", "xmas".
static func places() -> Array:
	return []


## Metres added to the ground height at (x, z): hills, river beds, basins. Called very often - keep it cheap.
static func height_offset(_x: float, _z: float) -> float:
	return 0.0


## Build the place. Called once per world, after the base map. root is the World node.
## Nine more camp beds beside the ranch one (which the world builds itself), on a bigger deck.
static func build(root: Node3D) -> void:
	var r := Node3D.new()
	r.name = "LifeBeds"
	root.add_child(r)
	var base := MapBuilder.BED_POS
	var plank := Color("#8a6a4a")
	# the deck grows to the right and to the front of the ranch one (no overlap: no flicker)
	Props.box(Vector3(4.6, 0.1, 6.1), plank, base + Vector3(5.0, 0.05, 1.35), r, 0.0)
	Props.box(Vector3(4.2, 0.1, 2.7), plank, base + Vector3(0.6, 0.05, 3.05), r, 0.0)
	var beds := LifeMoves.beds()
	for i in range(1, beds.size()):
		var c: Vector3 = beds[i]
		_cot(r, c, root)
		Interactable.make(root, c + Vector3(0.7, 0.4, 0.0), 1.6,
			func(p: Node) -> String: return "E: Sleep in the camp bed (skip the night when everyone is in bed)" if p.get("carrying") == "" and p.get("state") == "walk" else "",
			func(p: Node) -> void: (p as Player).go_to_sleep(c), "LifeBed%d" % i)
	LifeWash.build(root)


## One camp bed like the ranch one (frame, mattress, quilt, pillow, head- and footboard); c = the
## middle of the bed at deck-top height.
static func _cot(r: Node3D, c: Vector3, root: Node3D) -> void:
	var wood := Color("#6b4a32")
	var b := c - Vector3(0, 0.1, 0)
	Props.box(Vector3(1.15, 0.28, 2.1), wood, b + Vector3(0, 0.3, 0), r, 0.0)
	Props.box(Vector3(1.05, 0.16, 2.0), Color("#efe6d6"), b + Vector3(0, 0.52, 0), r, 0.0)
	Props.box(Vector3(1.09, 0.1, 1.25), Color("#a8323a"), b + Vector3(0, 0.62, 0.36), r, 0.0)
	Props.box(Vector3(1.09, 0.1, 0.16), Color("#efe6d6"), b + Vector3(0, 0.63, -0.3), r, 0.0)
	Props.box(Vector3(0.7, 0.13, 0.4), Color("#ffffff"), b + Vector3(0, 0.66, -0.7), r, 0.0)
	Props.box(Vector3(1.15, 0.85, 0.1), wood, b + Vector3(0, 0.58, -1.08), r, 0.0)
	Props.box(Vector3(1.15, 0.45, 0.1), wood, b + Vector3(0, 0.38, 1.08), r, 0.0)
	Props.collider_box(Vector3(1.15, 0.6, 2.2), Transform3D(Basis(), b + Vector3(0, 0.3, 0)), root)


## Host only. A player asked for something: Game.request("life_<verb>", [args]) arrives here.
## Check every argument (Game._int_arg / Game._str_arg), change your state, then Game.ext_sync("life").
## Return true when the action was yours.
## "life_wash" [spot]: the player stands at the washstand / shower and starts. A tiny reward: a little energy.
static func handle(peer: int, action: String, args: Array) -> bool:
	if action != "life_wash":
		return false
	var all := LifeWash.spots()
	var spot := Game._int_arg(args, 0, 0, all.size() - 1)
	if spot < 0 or _busy.has(peer) or spot_busy(spot):
		return true
	var pn: Node3D = Game._player_node(peer)
	if pn == null or pn.global_position.distance_to(LifeWash.stand_point(spot)) > 2.5:
		return true
	var kind: String = all[spot][0]
	var row: Array = [kind, spot, Time.get_ticks_msec()]
	_busy[peer] = row
	_rebuild_view()
	Game.ext_sync("life")
	var en := 5 if kind == "brush" else 10
	if peer == Net.my_id():
		Game._local_eat(0, en)
	else:
		Game._eat.rpc_id(peer, 0, en)
	Game._toast_to(peer, "Fresh! Sparkling teeth (+energy)" if kind == "brush" else "Fresh! A hot shower (+energy)")
	(Engine.get_main_loop() as SceneTree).create_timer(LifeWash.length(kind) + 0.3).timeout.connect(func() -> void:
		if _busy.get(peer) == row:
			_busy.erase(peer)
			_rebuild_view()
			Game.ext_sync("life"))
	return true


## Is somebody at this wash spot right now (every screen)?
static func spot_busy(spot: int) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	for r in _view:
		if int(r[2]) == spot and now - float(r[3]) < LifeWash.length(String(r[1])):
			return true
	return false


## Who washes where, for the wash corner: rows [peer, kind, spot, start time in seconds on this clock].
static func rows() -> Array:
	return _view


static func _rebuild_view() -> void:
	_view.clear()
	for peer in _busy:
		var r: Array = _busy[peer]
		_view.append([int(peer), String(r[0]), int(r[1]), float(r[2]) / 1000.0])


## Who is brushing or showering right now, with how long they have been at it (a friend who joins late
## starts the same moves part-way through). Small: at most one short row per player.
static func state() -> Dictionary:
	var out: Array = []
	var now := Time.get_ticks_msec()
	for peer in _busy:
		var r: Array = _busy[peer]
		out.append([int(peer), 0 if r[0] == "brush" else 1, int(r[1]), now - int(r[2])])
	return {"busy": out}


## Take a state from a save file or from the host. {} means a brand-new game: reset to defaults.
## Never trust it: check every type and range (numbers come back from a save as floats).
static func apply_state(d: Dictionary) -> void:
	_view.clear()
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.get_multiplayer().is_server():
		_busy.clear()                          # host / save file: nobody is half-way through washing
		return
	var rows_in: Variant = d.get("busy", [])
	if not rows_in is Array:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var all := LifeWash.spots()
	for r in rows_in as Array:
		if not r is Array or (r as Array).size() < 4:
			continue
		var peer := int(r[0])
		var kind := "brush" if int(r[1]) == 0 else "shower"
		var spot := int(r[2])
		var age := clampf(float(r[3]) / 1000.0, 0.0, 30.0)
		if spot < 0 or spot >= all.size() or all[spot][0] != kind or _view.size() >= 16:
			continue
		_view.append([peer, kind, spot, now - age])


## Rule checks for the unit tests (empty = pass).
static func selftest() -> Array:
	var fails: Array = []
	var beds := LifeMoves.beds()
	if beds.size() < 10:
		fails.append("life: fewer than 10 camp beds")
	for i in beds.size():
		for j in range(i + 1, beds.size()):
			var a: Vector3 = beds[i]
			var b: Vector3 = beds[j]
			# a bed and the standing spot beside it must not touch the next bed
			if absf(a.z - b.z) < 2.3 and absf(a.x - b.x) < 1.6:
				fails.append("life: camp beds %d and %d overlap" % [i, j])
	if LifeMoves.T_TURN >= LifeMoves.T_SIT or LifeMoves.T_SIT > LifeMoves.T_SWING or LifeMoves.T_SWING >= LifeMoves.T_LIE or LifeMoves.T_LIE >= LifeMoves.T_COVER:
		fails.append("life: the lying-down timeline is out of order")
	if LifeWash.spots().size() < 2 or LifeWash.spots()[0][0] != "brush" or LifeWash.spots()[1][0] != "shower":
		fails.append("life: the wash corner needs a washstand and a shower")
	for spot in LifeWash.spots().size():
		var sp := LifeWash.stand_point(spot)
		for b in LifeMoves.beds():
			if Vector2(sp.x - (b as Vector3).x, sp.z - (b as Vector3).z).length() < 1.3:
				fails.append("life: wash spot %d stands in a bed" % spot)
	if LifeMoves.T_REST + 1.4 > 5.05:
		fails.append("life: E to lying down takes longer than 5 s")
	if LifeMoves.SCOOP_THROW > 0.55:
		fails.append("life: the snowball waits longer than the scoop takes")
	return fails


## Screenshot helper: `--shot ext_life` (or ext_life_anything) lands here. main is scenes/main.gd;
## call main._save_shot("name") to save shots/ext_life..._name.png, then main.get_tree().quit().
## ext_life_bed: getting into bed (4 frames) and up again; ext_life_pick: a snowball scoop and a crate lift;
## ext_life_bodies: every person lying in a bed.
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await LifeShots.run(mode, main, player)
