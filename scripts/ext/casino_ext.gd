class_name CasinoExt
extends RefCounted
## Feature seat "casino": "The Lucky Reindeer", a small cosy casino on Riverside Row, across from New Evergreen.
## PRETEND MONEY ONLY: chips are bought from the shared ranch wallet (a small daily limit per player), nothing
## can be bought with real money and nothing links outside the game. The odds are printed on a card.
## Rules: scripts/ext/casino/casino_rules.gd. Hall + machines: casino_hall.gd. Panel: casino_panel.gd.
## The game calls these functions through scripts/ext/ext.gd (class Ext) - do not edit the shared files.

## false = the game behaves exactly as if this feature did not exist. Set true when it works.
const ON := true

## The hall (x 316..336, z 270..286), door on the south side, facing Riverside Row.
const CENTER := Vector3(326, 0, 278)
const NAME := "The Lucky Reindeer"
const MAX_NAMES := 40

## Host state. Player name -> [chips, game day of the buys below, chips bought that day].
static var players: Dictionary = {}
## Last spin of every machine: [seq, a, b, c, bet, win, player name]. For a slot a, b, c are the reel
## stops; for the wheel a is the slice. seq goes up by one on every spin, so every PC animates it once.
static var machines: Array = []
## Host only.
static var _busy: Dictionary = {}
static var _rng: RandomNumberGenerator = null
## Test hook: the next roll(s) to hand out instead of random ones (selftest and screenshots only).
static var force: Array = []


static func flat_rects() -> Array:
	if MapPlan.rehoused("casino"):   # --- rh1 seat --- the plan's pad is level
		return []
	return [Rect2(310, 262, 34, 30)]


static func roads() -> Array:
	return []


static func places() -> Array:
	var c := MapPlan.from_today("casino", CENTER)   # --- rh1 seat --- on its pad on the new map
	return [[NAME, Vector2(c.x, c.z), "fun"]]


static func height_offset(_x: float, _z: float) -> float:
	return 0.0


static func build(root: Node3D) -> void:
	if machines.size() != CasinoRules.MACHINES:
		apply_state({})
	CasinoHall.make(root)


# ------------------------------------------------------------------ state helpers

static func _blank_machine() -> Array:
	return [0, 0, 0, 0, 0, 0, ""]


## [chips, day, bought today] for a player, with the daily count reset on a new game day.
static func row_of(nm: String) -> Array:
	var r: Array = players.get(nm, [0, Game.day, 0])
	if int(r[1]) != Game.day:
		r = [int(r[0]), Game.day, 0]
	return r


static func chips_of(nm: String) -> int:
	return int(row_of(nm)[0])


static func buy_left(nm: String) -> int:
	return CasinoRules.DAILY_CAP - int(row_of(nm)[2])


static func _put(nm: String, r: Array) -> void:
	if not players.has(nm) and players.size() >= MAX_NAMES:
		for k: String in players.keys():
			if int(players[k][0]) == 0:
				players.erase(k)
				break
	players[nm] = r


static func _near(peer: int) -> bool:
	var p := Game._player_node(peer)
	if p == null:
		return false
	var d := MapPlan.to_today("casino", p.global_position) - CENTER   # --- rh1 seat --- today's numbers on either map
	return absf(d.x) < 12.0 and absf(d.z) < 11.0 and absf(d.y) < 6.0


static func _roll(hi: int) -> int:
	if not force.is_empty():
		return clampi(int(force.pop_front()), 0, hi)
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	return _rng.randi_range(0, hi)


# ------------------------------------------------------------------ host requests

static func handle(peer: int, action: String, args: Array) -> bool:
	if not action.begins_with("casino_"):
		return false
	var why := act(Net.player_name(peer), action, args, _near(peer))
	if why != "" and why != "-":
		Game._toast_to(peer, why)
	return true


## Host: do one request for player `nm`. Returns "" when done, "-" when refused without a word
## (malformed or not in the hall), or a sentence for the player.
static func act(nm: String, action: String, args: Array, near: bool) -> String:
	if nm == "" or nm.length() > 32:
		return "-"
	var r := row_of(nm)
	match action:
		"casino_buy":
			var n := Game._int_arg(args, 0, 1, CasinoRules.DAILY_CAP)
			if n < 1 or not near:
				return "-"
			var left := CasinoRules.DAILY_CAP - int(r[2])
			if n > left:
				return "The cashier can only sell you %d more chips today (%d a day each)." % [left, CasinoRules.DAILY_CAP]
			if int(r[0]) + n > CasinoRules.MAX_HOLD:
				return "Your chip tray is full - cash some out first."
			var cost := n * CasinoRules.CHIP
			if Game.wallet < cost:
				return "The ranch wallet does not have %s for %d chips." % [Defs.money(cost), n]
			Game.wallet -= cost
			Game._mark("econ")
			_put(nm, [int(r[0]) + n, int(r[1]), int(r[2]) + n])
			Game.ext_sync("casino")
			return ""
		"casino_cash":
			var n := Game._int_arg(args, 0, 1, CasinoRules.MAX_HOLD)
			if n < 1 or not near or n > int(r[0]):
				return "-"
			Game.wallet += n * CasinoRules.CHIP
			Game._mark("econ")
			_put(nm, [int(r[0]) - n, int(r[1]), int(r[2])])
			Game.ext_sync("casino")
			return ""
		"casino_spin":
			var m := Game._int_arg(args, 0, 0, CasinoRules.MACHINES - 1)
			var bet := Game._int_arg(args, 1, CasinoRules.BET_MIN, CasinoRules.BET_MAX)
			if m < 0 or bet < CasinoRules.BET_MIN or not near:
				return "-"
			if int(r[0]) < bet:
				return "Not enough chips - the cashier sells them at the counter."
			var now := Time.get_ticks_msec()
			if now < int(_busy.get(m, 0)):
				return "-"
			_busy[m] = now + CasinoRules.BUSY_MS[m]
			var seq := int(machines[m][0]) + 1
			var win := 0
			if CasinoRules.KIND[m] == "wheel":
				var idx := _roll(CasinoRules.WHEEL.size() - 1)
				win = CasinoRules.WHEEL[idx] * bet
				machines[m] = [seq, idx, 0, 0, bet, win, nm]
			else:
				var st := [_roll(9), _roll(9), _roll(9)]
				win = CasinoRules.slot_pay_stops(st) * bet
				machines[m] = [seq, st[0], st[1], st[2], bet, win, nm]
			_put(nm, [int(r[0]) - bet + win, int(r[1]), int(r[2])])
			Game.ext_sync("casino")
			return ""
	return "-"


# ------------------------------------------------------------------ save / late join

static func state() -> Dictionary:
	return {"p": players.duplicate(true), "m": machines.duplicate(true)}


static func _num(v: Variant) -> bool:
	return (v is int or v is float) and is_finite(float(v))


static func apply_state(d: Dictionary) -> void:
	players = {}
	machines = []
	_busy = {}
	for i in CasinoRules.MACHINES:
		machines.append(_blank_machine())
	var p: Variant = d.get("p")
	if p is Dictionary:
		for k: Variant in (p as Dictionary):
			var v: Variant = (p as Dictionary)[k]
			if not (k is String) or (k as String).length() < 1 or (k as String).length() > 32:
				continue
			if not (v is Array) or (v as Array).size() != 3 or not (_num(v[0]) and _num(v[1]) and _num(v[2])):
				continue
			if players.size() >= MAX_NAMES:
				break
			players[k] = [clampi(int(v[0]), 0, CasinoRules.MAX_HOLD), maxi(int(v[1]), 1), clampi(int(v[2]), 0, CasinoRules.DAILY_CAP)]
	var m: Variant = d.get("m")
	if m is Array:
		for i in mini((m as Array).size(), CasinoRules.MACHINES):
			var row: Variant = (m as Array)[i]
			if not (row is Array) or (row as Array).size() != 7:
				continue
			var ok := true
			for j in 6:
				ok = ok and _num(row[j])
			if not ok or not (row[6] is String):
				continue
			var hi := CasinoRules.WHEEL.size() - 1 if CasinoRules.KIND[i] == "wheel" else 9
			machines[i] = [maxi(int(row[0]), 0), clampi(int(row[1]), 0, hi), clampi(int(row[2]), 0, 9), clampi(int(row[3]), 0, 9),
				clampi(int(row[4]), 0, CasinoRules.BET_MAX), clampi(int(row[5]), 0, CasinoRules.BET_MAX * 50), (row[6] as String).substr(0, 32)]


# ------------------------------------------------------------------ rule checks

static func selftest() -> Array:
	var fails: Array = []
	var keep_p := players.duplicate(true)
	var keep_m := machines.duplicate(true)
	var keep_w := Game.wallet
	var keep_day := Game.day
	# 1. every pay table returns 90..98 % over its whole outcome space (exact, not sampled)
	var s_rtp := CasinoRules.slot_rtp_permille()
	var w_rtp := CasinoRules.wheel_rtp_permille()
	if s_rtp < 900 or s_rtp > 980:
		fails.append("slot machine returns %s (must be 90-98%%)" % CasinoRules.pct(s_rtp))
	if w_rtp < 900 or w_rtp > 980:
		fails.append("prize wheel returns %s (must be 90-98%%)" % CasinoRules.pct(w_rtp))
	print("[casino] selftest: slots return %s (pays on %s of spins), wheel returns %s" % [CasinoRules.pct(s_rtp), CasinoRules.pct(CasinoRules.slot_hit_permille()), CasinoRules.pct(w_rtp)])
	for strip: Array in CasinoRules.STRIPS:
		if strip.size() != 10:
			fails.append("a reel strip does not have 10 stops")
	if CasinoRules.slot_pay(4, 4, 4) != 50 or CasinoRules.slot_pay(4, 4, 0) != 4 or CasinoRules.slot_pay(0, 1, 0) != 1 or CasinoRules.slot_pay(0, 2, 3) != 0:
		fails.append("slot pay table gives wrong amounts")
	# 2. buying, the daily cap, the wallet
	apply_state({})
	Game.day = 7
	Game.wallet = 10000
	var nm := "Tester"
	if act(nm, "casino_buy", [10], false) != "-" or chips_of(nm) != 0:
		fails.append("chips were sold to someone outside the hall")
	if act(nm, "casino_buy", [10], true) != "" or chips_of(nm) != 10 or Game.wallet != 9000:
		fails.append("buying 10 chips did not take $10 from the wallet")
	if act(nm, "casino_buy", [40], true) != "" or chips_of(nm) != 50:
		fails.append("buying up to the daily limit failed")
	if act(nm, "casino_buy", [1], true) == "" or chips_of(nm) != 50 or Game.wallet != 5000:
		fails.append("the daily limit of %d chips can be passed" % CasinoRules.DAILY_CAP)
	Game.day = 8
	if buy_left(nm) != CasinoRules.DAILY_CAP or act(nm, "casino_buy", [5], true) != "" or chips_of(nm) != 55:
		fails.append("the daily limit does not start again on a new day")
	Game.wallet = 300
	if act(nm, "casino_buy", [5], true) == "" or Game.wallet != 300 or chips_of(nm) != 55:
		fails.append("chips were sold although the wallet could not pay")
	# 3. bad requests are refused and change nothing
	var before := state().hash()
	var bad: Array = [["casino_buy", []], ["casino_buy", [0]], ["casino_buy", [-5]], ["casino_buy", [51]], ["casino_buy", ["10"]], ["casino_buy", [2.5]],
		["casino_cash", [0]], ["casino_cash", [56]], ["casino_cash", [-1]], ["casino_cash", [true]],
		["casino_spin", [0, 0]], ["casino_spin", [0, 6]], ["casino_spin", [6, 1]], ["casino_spin", [-1, 1]], ["casino_spin", ["0", 1]], ["casino_spin", [0]], ["casino_spin", [0, 1.0]],
		["casino_steal", [5]]]
	for b: Array in bad:
		if act(nm, String(b[0]), b[1], true) == "":
			fails.append("a bad request was accepted: %s %s" % [b[0], str(b[1])])
	if act("", "casino_buy", [5], true) == "" or act("x".repeat(40), "casino_buy", [5], true) == "":
		fails.append("a request without a proper player name was accepted")
	if state().hash() != before or Game.wallet != 300:
		fails.append("a refused request still changed chips or money")
	# 4. spins: the bet leaves, the pay table decides the win, never below zero chips
	_busy = {}
	force = [9, 2, 7]   # reindeer, reindeer, reindeer
	var c0 := chips_of(nm)
	if act(nm, "casino_spin", [0, 2], true) != "" or chips_of(nm) != c0 - 2 + 100 or int(machines[0][5]) != 100 or int(machines[0][0]) != 1:
		fails.append("three reindeer with a bet of 2 did not pay 100 chips")
	force = [0]
	if act(nm, "casino_spin", [0, 1], true) == "":
		fails.append("a machine took a new spin while its reels were still turning")
	force = []
	_busy = {}
	force = [1]   # wheel slice 1 = 0
	c0 = chips_of(nm)
	if act(nm, "casino_spin", [CasinoRules.WHEEL_ID, 5], true) != "" or chips_of(nm) != c0 - 5:
		fails.append("a losing wheel spin did not take exactly the bet")
	_busy = {}
	force = [0]   # wheel slice 0 = 10x
	c0 = chips_of(nm)
	if act(nm, "casino_spin", [CasinoRules.WHEEL_ID, 1], true) != "" or chips_of(nm) != c0 - 1 + 10:
		fails.append("the top wheel slice did not pay 10 x the bet")
	force = []
	players["Poor"] = [1, Game.day, 0]
	_busy = {}
	if act("Poor", "casino_spin", [1, 2], true) == "" or chips_of("Poor") != 1:
		fails.append("a bet bigger than the chips held was accepted")
	for i in 200:
		_busy = {}
		act("Poor", "casino_spin", [i % CasinoRules.MACHINES, 1], true)
		if chips_of("Poor") < 0:
			fails.append("chips went below zero")
			break
	# 5. cashing out puts the chips back into the wallet as whole cents
	var w0 := Game.wallet
	c0 = chips_of(nm)
	if act(nm, "casino_cash", [c0], true) != "" or chips_of(nm) != 0 or Game.wallet != w0 + c0 * CasinoRules.CHIP:
		fails.append("cashing out did not pay %d cents per chip" % CasinoRules.CHIP)
	if act(nm, "casino_cash", [1], true) == "" or Game.wallet < 0:
		fails.append("cashed out chips that were not there")
	# 6. save / late join round trip, junk refused
	var rt := state()
	apply_state(JSON.parse_string(JSON.stringify(rt)))
	if JSON.stringify(state()) != JSON.stringify(rt):
		fails.append("chips change when saved and loaded")
	apply_state({"p": {"A": [99999, 1, 999], "B": "x", 5: [1, 1, 1], "": [1, 1, 1], "C": [-4, 0, -3]}, "m": [[1, 99, 99, 99, 99, 9999, "Z"], "x", [1, 2]]})
	if chips_of("A") != CasinoRules.MAX_HOLD or players.has("B") or players.has("") or players.size() != 2 or chips_of("C") != 0:
		fails.append("apply_state() lets junk players through")
	if int(machines[0][1]) > 9 or int(machines[0][5]) > CasinoRules.BET_MAX * 50 or machines.size() != CasinoRules.MACHINES:
		fails.append("apply_state() lets junk machine results through")
	apply_state({})
	if not players.is_empty() or machines.size() != CasinoRules.MACHINES:
		fails.append("a new game does not start with no chips")
	if var_to_bytes(state()).size() > 2000:
		fails.append("casino state is too big to send")
	# put everything back
	force = []
	_busy = {}
	players = keep_p
	machines = keep_m
	if machines.size() != CasinoRules.MACHINES:
		apply_state({})
	Game.wallet = keep_w
	Game.day = keep_day
	return fails


## Screenshot helper: `--shot ext_casino_test` (rule checks), ext_casino_all (all pictures),
## ext_casino_top, ext_casino_friend (joined friend: buy, spin, cash out), ext_casino_host (host watches).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await CasinoShots.run(mode, main, player)
