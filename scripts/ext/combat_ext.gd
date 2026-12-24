class_name CombatExt
extends RefCounted
## Feature seat "combat": punching and knock-over, weapons shop, bears and bear battles.
## This file belongs to the combat seat. Put the real work in your own new files and call them from here.
## The game calls these functions through scripts/ext/ext.gd (class Ext) - do not edit the shared files.
## Everything here must give the SAME result on every player's PC (no randomness without a fixed seed).

## false = the game behaves exactly as if this feature did not exist. Set true when it works.
const ON := true

const NetScript := preload("res://scripts/ext/combat/combat_net.gd")
const BearScript := preload("res://scripts/ext/combat/combat_bear.gd")
const ShopScript := preload("res://scripts/ext/combat/combat_shop.gd")
const GunNetScript := preload("res://scripts/ext/combat/gun_net.gd")
const RangeScript := preload("res://scripts/ext/combat/gun_range.gd")

## The gun rack (revolver, rifles, shotguns, the festive ones) and the shooting range behind the shop.
## false = no guns: the shop keeps only its toy gear.
const GUNS := true

## Bonk & Bramble Outfitters (the toy-gear shop). false = no shop, gear cannot be bought or held.
const SHOP := true
const SHOP_POS := Vector3(-276.0, 0.0, 74.0)       # south-east edge of Bear Woods, south of the ranch fence
const SHOP_REACH := 14.0                            # how close a buyer must stand
## peer id (as text) -> gear id the player holds ("" / missing = bare fists). Host decides, synced, saved.
static var held: Dictionary = {}

## The bear of Bear Woods. false = no bear, no sign, no map name.
const BEARS := true
static var BEAR_HOME := Vector3(-282.0, 0.0, -10.0)  # its den, at the east edge of the woods (x -360..-280, z -120..120), where you can see it
static var BEAR_LABEL := Vector2(-320.0, 0.0)        # the name on the paper map sits in the middle of the woods
static var BEAR_SIGN := Vector3(-276.0, 0.0, 6.0)    # the warning sign at the edge of the woods
static var BEAR_SIGN_YAW := PI * 0.5                 # the board faces east, towards the ranch
static var _bear_synced := false


## --- rh2 seat --- Re-housing (docs/full/MAP_PLAN.md section 5): Bonk & Bramble stands on its Main Street pad
## ("outfitters"), Bramble's Range on its Bear Woods Road pad ("range"), each its own frame; the bear's den moves into
## the plan's Bear Woods (free ground, well off Bear Woods Road), its warning sign to the woods' edge by the range.
static func sync_bear() -> void:
	if _bear_synced:
		return
	_bear_synced = true
	if not MapPlan.on():
		return
	var den := Vector3(1010.0, 0.0, -1010.0)
	for c: Vector2 in [Vector2(1010, -1010), Vector2(960, -1020), Vector2(1060, -1000), Vector2(940, -980), Vector2(1100, -1040)]:
		if MapPlan.road_dist(c.x, c.y) > 30.0 and MapPlan.free_ground(c.x, c.y, 6.0) and MapPlan.is_wild(c.x, c.y):
			den = Vector3(c.x, 0.0, c.y)
			break
	BEAR_HOME = den
	BEAR_LABEL = Vector2(den.x + 20.0, den.z - 30.0)
	# the sign: by the range's pad, on the woods side of Bear Woods Road, facing the road
	var a := MapPlan.anchor("range")
	var sp := a * Vector3(-30.0, 0.0, 2.0)
	BEAR_SIGN = Vector3(sp.x, 0.0, sp.z)
	BEAR_SIGN_YAW = a.basis.get_euler().y


## --- rh2 seat --- where the shop's middle stands in the world (SHOP_POS today, its pad on the new map).
static func shop_pos() -> Vector3:
	return MapPlan.from_today("outfitters", SHOP_POS)


## --- rh2 seat --- level distance from a world point to the shop's middle, measured in the shop's own numbers.
static func shop_dist(p: Vector3) -> float:
	var q := MapPlan.to_today("outfitters", p)
	return Vector2(q.x - SHOP_POS.x, q.z - SHOP_POS.z).length()
const BEAR_HP := 60                             # hit points (a punch takes 6, a pan 12, a bat 18, guns: GunDefs "bear")
const HP_PER_BOP := 6                           # toy gear "bear" numbers are in bops (1 bop = 6 hit points)
const BEAR_REWARD := 6000                       # cents for the ranch when it runs off ...
const BEAR_HELPER := 4000                       # ... plus this much for every player who landed a hit
const BEAR_JOB := "Chase the bear out of Bear Woods"
static var bear_hp := BEAR_HP
static var bear_day := 0                        # the day it was chased off (0 = it is at home)

# ---- punch rules (the host uses exactly these; selftest() checks them)
const REACH := 2.3        # metres between the two players (a little generous: friends are shown slightly late)
const REACH_Y := 1.6      # no punching someone on a roof from the street
const FACING := 0.35      # how squarely you must face them (cosine)
const COOLDOWN := 0.6     # seconds between punches
const IMMUNE := 5.0       # seconds after a knock-over in which the same player cannot be knocked again
const PUSH := 2.6         # a short comic tumble, not a launch
const PUSH_UP := 2.5

## Host option: friends can knock each other over (true) or punches are only for show (false).
static var pvp := true
## The shooting range's best rounds: [[name, score], ...] best first (saved with the ranch).
static var range_best: Array = []
## peer id (as text) -> the gun a player borrowed at the range to try (free range rounds, stays there).
static var loans: Dictionary = {}


static func forward(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


static func cooldown_ok(now: float, last: float) -> bool:
	return now - last >= COOLDOWN - 0.08


## May a punch from att_pos, facing yaw, knock over the player at vic_pos?
## vic_down = already on the ground, sitting, driving or just got up.
static func can_hit(att_pos: Vector3, yaw: float, vic_pos: Vector3, vic_down: bool) -> bool:
	if vic_down:
		return false
	var to := vic_pos - att_pos
	if absf(to.y) > REACH_Y:
		return false
	to.y = 0.0
	var d := to.length()
	if d > REACH:
		return false
	if d < 0.05:
		return true
	return forward(yaw).dot(to / d) >= FACING


static func push_for(yaw: float) -> Vector3:
	return forward(yaw) * PUSH + Vector3(0.0, PUSH_UP, 0.0)


static func net(tree: SceneTree) -> Node:
	var w := tree.get_first_node_in_group("world")
	return w.get_node_or_null("CombatNet") if w else null


## Ground kept flat and free of forest: Array of Rect2 (x, z, width, depth) in metres.
static func flat_rects() -> Array:
	var out: Array = []
	if SHOP and not MapPlan.rehoused("outfitters"):   # --- rh2 seat --- the new map levels the pads itself
		out.append(Rect2(SHOP_POS.x - 10.0, SHOP_POS.z - 9.0, 20.0, 18.0))
	if SHOP and GUNS and not MapPlan.rehoused("range"):
		out.append(GunRange.flat_rect())
	return out


## Extra roads, same rows as MapBuilder.SIDE_ROADS: [[Vector2(x, z), Vector2(x, z)], width, "asphalt" or "dirt"].
## One row = one straight piece; a bend is several rows. They get a road surface and show on the map.
static func roads() -> Array:
	return []


## Names on the paper map: rows [name, Vector2(x, z), kind]; kind is one of "town", "fun", "shop", "poi", "xmas".
static func places() -> Array:
	var out: Array = []
	sync_bear()
	if BEARS:   # --- rh2 seat --- BEAR_LABEL sits by the den in the plan's Bear Woods on the new map
		out.append(["Bear Woods", BEAR_LABEL, "poi"])
	if SHOP:
		var sl := MapPlan.from_today("outfitters", SHOP_POS + Vector3(6.0, 0.0, 0.0))   # --- rh2 seat ---
		out.append([CombatGear.SHOP_NAME, Vector2(sl.x, sl.z), "shop"])
	if SHOP and GUNS:
		out.append([GunRange.PLACE_NAME, GunRange.label_spot(), "fun"])
	return out


## Metres added to the ground height at (x, z): hills, river beds, basins. Called very often - keep it cheap.
static func height_offset(_x: float, _z: float) -> float:
	return 0.0


## Build the place. Called once per world, after the base map. root is the World node.
static func build(root: Node3D) -> void:
	sync_bear()   # --- rh2 seat --- the den and sign in the plan's Bear Woods on the new map
	var n: Node = NetScript.new()
	n.name = "CombatNet"
	root.add_child(n)
	var yard := Settings.cl_yard   # --- yard --- the test world keeps the fight and gun logic, not the places (bear, shop, range)
	if BEARS and not yard:
		var b: Node3D = BearScript.new()
		b.name = "CombatBear"
		root.add_child(b)
		_bear_sign(root)
	if SHOP and not yard:
		var sh: Node3D = ShopScript.new()
		sh.name = "CombatShop"
		root.add_child(sh)
	if SHOP and GUNS:
		var gn: Node = GunNetScript.new()
		gn.name = "GunNet"
		root.add_child(gn)
		if not yard:
			var rg: Node3D = RangeScript.new()
			rg.name = "GunRange"
			root.add_child(rg)


## A gun this player borrowed at the range (not the ranch's own).
static func on_loan(peer: int, gun: String) -> bool:
	return gun != "" and String(loans.get(str(peer), "")) == gun


## The gear a player holds ("" = bare fists).
static func held_by(peer: int) -> String:
	var id := String(held.get(str(peer), ""))
	return id if CombatGear.holdable(id) else ""


## Bramble's job: guide the local player to the bear (arrow + minimap line from the nav seat).
static func start_bear_job() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if not BEARS:
		return
	if bear_day != 0 and bear_day == Game.day:
		Events.toast.emit("Bramble: The bear is asleep deep in the woods. Come back tomorrow!")
		return
	var w := tree.get_first_node_in_group("world") if tree else null
	var b: Node3D = w.get_node_or_null("CombatBear") if w else null
	var at := Vector2(BEAR_HOME.x, BEAR_HOME.z)
	if b:
		at = Vector2(b.global_position.x, b.global_position.z)
	Events.toast.emit("Bramble: %s! Bop it until it runs off - everyone who lands a hit earns money for the ranch." % BEAR_JOB)
	NavExt.track(BEAR_JOB, at, "combat_bear")


static func _bear_sign(root: Node3D) -> void:
	var s := Node3D.new()
	s.name = "BearWoodsSign"
	root.add_child(s)
	sync_bear()
	s.position = Vector3(BEAR_SIGN.x, MapBuilder.height(BEAR_SIGN.x, BEAR_SIGN.z), BEAR_SIGN.z)
	s.rotation.y = BEAR_SIGN_YAW   # the board faces east, towards the ranch (the road on the new map)
	var wood := Toon.mat(Color("#8a5a33"), 0.6)
	var board_col := Toon.mat(Color("#f3e3bf"), 0.0)
	for x: float in [-1.1, 1.1]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.16, 2.3, 0.16)
		post.mesh = pm
		post.material_override = wood
		post.position = Vector3(x, 1.15, -0.13)
		s.add_child(post)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.9, 1.25, 0.1)
	board.mesh = bm
	board.material_override = board_col
	board.position = Vector3(0, 1.75, 0)
	s.add_child(board)
	for side: float in [1.0]:
		var l := Label3D.new()
		l.text = "BEAR WOODS\nBeware of the bear!\nBop it (R) to chase it off.\nGear: Bonk & Bramble, just south"
		l.font = load("res://assets/fonts/fredoka/Fredoka-Bold-Static.ttf")
		l.font_size = 46
		l.pixel_size = 0.0036
		l.outline_size = 0
		l.modulate = Color("#3a2414")
		l.position = Vector3(0, 1.75, 0.056 * side)
		l.rotation.y = 0.0 if side > 0.0 else PI
		s.add_child(l)


## Host only. A player asked for something: Game.request("combat_<verb>", [args]) arrives here.
## Check every argument (Game._int_arg / Game._str_arg), change your state, then Game.ext_sync("combat").
## Return true when the action was yours.
static func handle(peer: int, action: String, args: Array) -> bool:
	match action:
		"combat_buy":
			var i := Game._int_arg(args, 0, 1, CombatGear.count())
			var id := CombatGear.id_at(i)
			var pn := Game._player_node(peer)
			if id == "" or pn == null:
				return true
			if not SHOP or shop_dist(pn.global_position) > SHOP_REACH:   # --- rh2 seat --- in the shop's own numbers
				return true
			if CombatGear.owned(id):
				Game._toast_to(peer, "The ranch already has the %s - press E to take it." % CombatGear.label(id))
				return true
			var price := CombatGear.price(id)
			if Game.wallet < price:
				Game._toast_to(peer, "Not enough money for the %s (%s)." % [CombatGear.label(id), CombatGear.money(price)])
				return true
			Game.wallet -= price
			Game.inventory[id] = 1
			held[str(peer)] = id
			Game._mark("econ")
			Game.ext_sync("combat")
			Game._announce("%s bought the %s at %s." % [Net.player_name(peer), CombatGear.label(id), CombatGear.SHOP_NAME])
			print("[combat] %d bought %s" % [peer, id])
			return true
		"combat_hold":
			var i := Game._int_arg(args, 0, 0, CombatGear.count())
			if i < 0:
				return true
			var id := CombatGear.id_at(i)
			if id != "" and not CombatGear.owned(id):
				return true
			loans.erase(str(peer))
			if held_by(peer) != id:
				if id == "":
					held.erase(str(peer))
				else:
					held[str(peer)] = id
				Game.ext_sync("combat")
			return true
		"combat_ammo":
			# a box of rounds for the ranch storage (Bonk & Bramble's ammo shelf)
			var ai := Game._int_arg(args, 0, 0, GunDefs.AMMO_LIST.size() - 1)
			var am := GunDefs.ammo_at(ai)
			var pa := Game._player_node(peer)
			if am == "" or pa == null or not GUNS:
				return true
			if shop_dist(pa.global_position) > SHOP_REACH and not GunRange.near_counter(pa.global_position):   # --- rh2 seat ---
				return true
			var box: Dictionary = GunDefs.AMMO[am]
			if Game.wallet < int(box.price):
				Game._toast_to(peer, "Not enough money for %s (%s)." % [String(box.name).to_lower(), CombatGear.money(int(box.price))])
				return true
			if GunDefs.stock(am) >= 999:
				Game._toast_to(peer, "The ranch storage is full of %s." % String(box.name).to_lower())
				return true
			Game.wallet -= int(box.price)
			Game.inventory[am] = GunDefs.stock(am) + int(box.box)
			Game._mark("econ")
			Game._toast_to(peer, "%d %s for the ranch storage (%s)." % [int(box.box), String(box.name).to_lower(), CombatGear.money(int(box.price))])
			print("[combat] %d bought ammo %s" % [peer, am])
			return true
		"combat_try":
			var ti := Game._int_arg(args, 0, 0, GunDefs.LIST.size() - 1)
			if ti >= 0 and GUNS:
				GunRange.host_try(peer, GunDefs.id_at(ti))
			return true
		"combat_range":
			var rg := Game._player_node(peer)
			var w := Engine.get_main_loop() as SceneTree
			var r: Node = (w.get_first_node_in_group("world").get_node_or_null("GunRange") if w and w.get_first_node_in_group("world") else null)
			if r and rg:
				r.host_start(peer, Game._int_arg(args, 0, 0, 1))
			return true
		"combat_pvp":
			# only the host may change the house rule
			var v := Game._int_arg(args, 0, 0, 1)
			if peer != 1 or v < 0:
				return true
			if pvp != (v == 1):
				pvp = v == 1
				Game.ext_sync("combat")
				Game._announce("Friendly knock-overs are %s." % ("ON" if pvp else "OFF"))
			return true
	return false


## Your host state as plain JSON-safe values (numbers, strings, arrays, dictionaries). It is saved with the
## game and sent to friends who join late.
static func state() -> Dictionary:
	var h := {}
	for k in held:
		if Net.players.has(int(k)) or int(k) == 1:
			h[k] = held[k]
	var lo := {}
	for k in loans:
		if h.has(k) and h[k] == loans[k]:
			lo[k] = loans[k]
	return {"pvp": pvp, "bear_hp": bear_hp, "bear_day": bear_day, "held": h, "hp_v": 2, "range": range_best.duplicate(true), "loans": lo}


## Take a state from a save file or from the host. {} means a brand-new game: reset to defaults.
## Never trust it: check every type and range (numbers come back from a save as floats).
static func apply_state(d: Dictionary) -> void:
	var v: Variant = d.get("pvp", true)
	pvp = v if v is bool else true
	var hp: Variant = d.get("bear_hp", BEAR_HP)
	bear_hp = clampi(int(hp), 0, BEAR_HP) if (hp is int or hp is float) else BEAR_HP
	if not d.has("hp_v") and d.has("bear_hp"):
		bear_hp = clampi(bear_hp * HP_PER_BOP, 0, BEAR_HP)   # an old save counted 10 bops
	var bd: Variant = d.get("bear_day", 0)
	bear_day = maxi(0, int(bd)) if (bd is int or bd is float) else 0
	held = {}
	var hv: Variant = d.get("held", {})
	if hv is Dictionary:
		for k in hv:
			var id: Variant = hv[k]
			if k is String and String(k).is_valid_int() and id is String and CombatGear.holdable(id) and held.size() < 16:
				held[k] = id
	range_best = GunRange.clean_board(d.get("range", []))
	loans = {}
	var lv: Variant = d.get("loans", {})
	if lv is Dictionary:
		for k in lv:
			if held.has(k) and held[k] == lv[k] and GunDefs.is_gun(String(lv[k])):
				loans[k] = lv[k]


## Rule checks (the lead wires this into the unit tests). Empty list = all good.
static func selftest() -> Array:
	var bad: Array = []
	var o := Vector3(10, 0, 10)
	# facing -Z (yaw 0): a friend 1.5 m ahead is hit, one behind or beside is not
	if not can_hit(o, 0.0, o + Vector3(0, 0, -1.5), false):
		bad.append("punch: friend 1.5 m ahead should be hit")
	if can_hit(o, 0.0, o + Vector3(0, 0, 1.5), false):
		bad.append("punch: friend behind must not be hit")
	if can_hit(o, 0.0, o + Vector3(1.5, 0, 0), false):
		bad.append("punch: friend beside must not be hit")
	if can_hit(o, 0.0, o + Vector3(0, 0, -(REACH + 0.2)), false):
		bad.append("punch: friend out of reach must not be hit")
	if can_hit(o, 0.0, o + Vector3(0, REACH_Y + 0.5, -1.0), false):
		bad.append("punch: friend high above must not be hit")
	if can_hit(o, 0.0, o + Vector3(0, 0, -1.0), true):
		bad.append("punch: a friend who is down / seated / just got up must not be hit")
	if not can_hit(o, PI * 0.5, o + Vector3(-1.5, 0, 0), false):
		bad.append("punch: facing west should hit a friend to the west")
	if cooldown_ok(10.0, 9.8) or not cooldown_ok(10.0, 9.0):
		bad.append("punch: cooldown rule")
	var push := push_for(0.0)
	if push.z >= 0.0 or push.y <= 0.0 or push.length() > 8.0:
		bad.append("punch: push must go forward and up, capped")
	var keep := pvp
	apply_state({"pvp": "yes"})
	if pvp != true:
		bad.append("state: junk must fall back to defaults")
	apply_state({"pvp": false})
	if pvp or state().get("pvp") != false:
		bad.append("state: pvp off must survive a save")
	apply_state({})
	if not pvp:
		bad.append("state: new game must have knock-overs on")
	pvp = keep
	var keep_held := held.duplicate()
	apply_state({"held": {"5": "w_bat", "6": "rocket", "x": "w_pan", "7": 3}})
	if held_by(5) != "w_bat" or held_by(6) != "" or held.size() != 1:
		bad.append("state: held gear must keep only real gear")
	held = keep_held
	# guns: a gun can be held, old saves (bear health in bops) still load
	var keep_held2 := held.duplicate()
	apply_state({"held": {"5": "g_lever", "6": "g_nope"}})
	if held_by(5) != "g_lever" or held_by(6) != "":
		bad.append("state: a gun must be holdable, a made-up one not")
	var keep_hp := bear_hp
	apply_state({"bear_hp": 5})
	if bear_hp != 5 * HP_PER_BOP:
		bad.append("state: an old save's bear health must be scaled up")
	apply_state({"bear_hp": 33, "hp_v": 2, "range": [["Ann", 120], ["x", "y"], ["Bo", 300]]})
	if bear_hp != 33 or range_best.size() != 2 or String(range_best[0][0]) != "Bo":
		bad.append("state: new bear health and the range board must survive a save")
	apply_state({})
	bear_hp = keep_hp
	held = keep_held2
	bad.append_array(CombatGear.selftest())
	bad.append_array(GunDefs.selftest())
	bad.append_array(GunRange.selftest())
	return bad


## Screenshot helper: `--shot ext_combat` (or ext_combat_anything) lands here. main is scenes/main.gd;
## call main._save_shot("name") to save shots/ext_combat..._name.png, then main.get_tree().quit().
static func shot(mode: String, main: Node, player: Node3D) -> void:
	var tree: SceneTree = main.get_tree()
	await tree.process_frame
	if mode == "combat_test":
		var bad := selftest()
		if bad.is_empty():
			print("[combat] SELFTEST PASS")
		else:
			for b in bad:
				print("[combat] SELFTEST FAIL: ", b)
		tree.quit()
		return
	if mode == "combat_bear":
		var w := tree.get_first_node_in_group("world")
		var b: Node = w.get_node_or_null("CombatBear") if w else null
		if b:
			await b.bear_test(main, player)
		else:
			print("[combat] BEAR FAIL: no bear in this world")
			tree.quit()
		return
	if mode == "combat_duel":
		var n := net(tree)
		if n:
			await n.duel(main, player)
		return
	if mode == "combat_gear":
		var n := net(tree)
		if n:
			await n.gear_test(main, player)
		return
	if mode.begins_with("combat_guns"):
		await GunTest.run(mode, main, player)
		return
	tree.quit()
