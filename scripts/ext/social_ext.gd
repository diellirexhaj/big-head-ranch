class_name SocialExt
extends RefCounted
## Feature seat "social": the trade window between two players and the boxing ring at Snowglove Gym
## (docs/full/GAME_DESIGN.md, section 6.7 and the boxing part of section 16). The simple hand-over (G) belongs
## to the items seat.
## ui2 seat: the trade (scripts/ext/social/trade.gd), the radial wheel and the backpack screen (scripts/ui/).
## The hand-over with G stays the items seat's (ItemsExt.offer / accept); holding G on a friend asks to trade.
## Social seat: the boxing ring at Snowglove Gym (scripts/ext/social/box_*.gd: SocialBox, SocialBoxRules,
## SocialBoxPose, SocialBoxHud, SocialBoxBuild, SocialBag).
## Request names of this seat start with "social_"; picture tours with "ext_social".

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
	SocialTrade.trades = {}
	SocialTrade.asks = {}
	# host: once a second, while a trade is open, close it when the two walk apart or one leaves
	var n := Timer.new()
	n.name = "SocialTick"
	n.wait_time = 1.0
	n.autostart = true
	n.timeout.connect(func() -> void:
		if SocialTrade._is_host() and not (SocialTrade.trades.is_empty() and SocialTrade.asks.is_empty()):
			SocialTrade.tick())
	root.add_child(n)
	# --- social seat (boxing) --- the gym stands on the new map (its pad; a stand-in hall by the ranch in the
	# test yard). Today's map gets none: it is replaced this afternoon.
	if MapPlan.on():
		SocialBox.new().setup(root)


## Host only. Request names start with "social_". true = handled.
static func handle(peer: int, action: String, args: Array) -> bool:
	# --- social seat (boxing) ---
	if action == "social_box":
		if SocialBox.inst and is_instance_valid(SocialBox.inst):
			SocialBox.inst.handle(peer, args)
		return true
	if action == "social_bag":
		if args.size() == 1 and (args[0] is int or args[0] is float):
			SocialBag.host_score(peer, int(args[0]))
		return true
	return SocialTrade.handle(peer, action, args)


## Saved and sent to late joiners. {} = nothing yet. The trade's part ("trades") and the ring's part
## ("v", "box", "champ", "bag") share one dictionary.
static func state() -> Dictionary:
	var out := SocialTrade.state()
	# --- social seat (boxing) --- the match (small), the belt holder, the heavy bag's board
	out.merge({"v": 1, "box": SocialBox.m.duplicate(true), "champ": SocialBox.champ, "bag": SocialBag.board.duplicate(true)})
	return out


## Take a state from a save file or from the host. {} means a brand-new game: reset to defaults.
static func apply_state(d: Dictionary) -> void:
	SocialTrade.apply_state(d)
	# --- social seat (boxing) ---
	SocialBag.board = SocialBag.clean_board(d.get("bag", []))
	if SocialBag.inst and is_instance_valid(SocialBag.inst):
		SocialBag.inst.show_board()
	if d.is_empty():
		SocialBox.reset_state()
	else:
		var bx: Variant = d.get("box", {})
		# the host only takes a state from a save: a fight is never half-way through after a load
		SocialBox.m = SocialBox._blank() if SocialBox._is_host() else _clean_box(bx if bx is Dictionary else {})
		SocialBox.champ = str(d.get("champ", "")).left(40)
	if SocialBox.inst and is_instance_valid(SocialBox.inst):
		SocialBox.inst._show_state()


## A match from a save or the host, with only the keys and types the ring knows (JSON turns ints into floats).
static func _clean_box(d: Dictionary) -> Dictionary:
	var out := SocialBox._blank()
	for k: String in out:
		if not d.has(k):
			continue
		var v: Variant = d[k]
		var want: Variant = out[k]
		if want is String:
			out[k] = str(v).left(40)
		elif want is int and (v is int or v is float):
			out[k] = int(v)
		elif want is float and (v is int or v is float):
			out[k] = float(v)
		elif want is Dictionary and v is Dictionary:
			var bets := {}
			for pk: Variant in v:
				var b: Variant = v[pk]
				if b is Array and (b as Array).size() == 2:
					bets[str(pk)] = [int(b[0]), int(b[1])]
			out[k] = bets
	if not (String(out.st) in ["idle", "wait", "bets", "bell", "fight", "down", "break", "over"]):
		out = SocialBox._blank()
	return out


## Rule checks for the unit tests: a list of failure texts, empty = all passed.
static func selftest() -> Array:
	var bad := SocialShots.selftest()
	# --- social seat (boxing) ---
	bad.append_array(SocialBoxRules.selftest())
	var c := _clean_box({"st": "fight", "a": 2.0, "b": 3, "na": "Tom", "sa": 40, "bets": {"5": [1.0, 2000.0]}, "junk": 1})
	if int(c.a) != 2 or float(c.sa) != 40.0 or (c.bets as Dictionary).get("5", []) != [1, 2000] or c.has("junk"):
		bad.append("box: a match must survive the trip through JSON")
	if SocialBag.clean_board([["Tom", 120.0], ["x"], ["Mira", 9999]]) != [["Tom", 120], ["Mira", SocialBag.MAX_SCORE]]:
		bad.append("bag: the board must survive the trip through JSON")
	if String(_clean_box({"st": "nonsense"}).st) != "idle":
		bad.append("box: an unknown match state resets the ring")
	if not state().has("box"):
		bad.append("box: the seat state carries the ring next to the trades")
	return bad


## `--shot ext_social_wheel` (the wheel by real key presses, both window sizes), `ext_social_bag` (the backpack
## screen), `ext_social_host` / `ext_social_friend` (a trade between two PCs), `ext_social_test` (rules).
## Social seat: `ext_social_box_host` / `ext_social_box_friend` (two PCs box a fight by themselves, pictures from
## ringside on the host), `ext_social_gym` (the gym; on the new map also The Honest Cut, buying doors, the board).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	if mode.begins_with("social_box") or mode.begins_with("social_gym") or mode.begins_with("social_cut"):
		await SocialBoxShots.run(mode, main, player)
		return
	await SocialShots.run(mode, main, player)
