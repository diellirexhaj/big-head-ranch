class_name MoneyExt
extends RefCounted
## Feature seat "money": the bank branch "Snowcap Savings" - a shared ranch savings account (deposit,
## withdraw, a little interest every morning) and one small loan paid back a bit every morning.
## This file is the board: the rules (pure functions, tested in selftest()), the host requests, the saved
## state. The building is scripts/ext/money/money_bank.gd, the teller window + card is money_desk.gd,
## the screenshots are money_shots.gd. The game calls these functions through scripts/ext/ext.gd (class Ext).
## It fits in with the base game: money comes from and goes to the ranch wallet (Game.wallet), and
## Grandpa's big ranch loan (Game.loan) stays the base game's own - the card only shows it and pays it
## through the game's existing "pay_loan" request.
## Everything here must give the SAME result on every player's PC (no randomness without a fixed seed).

## false = the game behaves exactly as if this feature did not exist. Set true when it works.
const ON := true
## The Ranch Goods Stall (scripts/ext/money/money_market.gd) - false until it is finished and tested.
const MARKET_ON := true

const BANK := "Snowcap Savings"
## Middle of the building (x, z) and which way its front door looks (radians around y; 0 = door faces +z).
const SPOT := Vector2(150.0, 42.0)
const FACE_YAW := PI * 0.5   # the door looks east, onto the town plaza
const W := 14.0          # building width (along the front)
const D := 10.0          # building depth (the portico, steps and forecourt stand in front of it)
## Ground kept flat for the building and its little forecourt.
const LOT := Rect2(SPOT.x - 9.0, SPOT.y - 9.5, 21.0, 19.0)
const NEAR := 10.0       # host: the player who banks must stand this close to the teller window

const MAX_SAVINGS := 100000000     # $1,000,000 - the account is full above this
const INTEREST_BP := 50            # 0.50 % a day, in basis points (1/100 of a percent)
const INTEREST_CAP := 50000        # never more than $500 interest in one morning
const LOAN_STEPS: Array[int] = [25000, 50000, 100000]   # $250, $500, $1,000 - the only loans on offer
const LOAN_FEE_PCT := 10           # pay back 10 % more than you borrowed
const LOAN_DAYS := 5               # paid back over 5 mornings
const CATCH_UP_DAYS := 3           # a save that skipped days pays at most this many mornings at once
const LOG_KEEP := 8                # lines of history kept in the shared state

## Host truth, saved and sent to everyone.
static var savings := 0       # cents in the shared ranch savings account
static var owed := 0          # cents still owed on the small loan (0 = no loan)
static var daily := 0         # cents taken every morning while a loan runs
static var paid_day := 0      # the last game day whose morning was settled (0 = not started yet)
static var history: Array = []   # rows [day, kind, cents] - kind: dep, wd, int, loan, pay, miss


# ============================================================================== board
static func flat_rects() -> Array:
	if MapPlan.rehoused("bank_hq"):   # --- rh1 seat --- the plan's pad is level
		return []
	return [LOT, MoneyMarket.LOT] if MARKET_ON else [LOT]


static func roads() -> Array:
	return []


static func places() -> Array:
	var c := MapPlan.from_today("bank_hq", Vector3(SPOT.x, 0.0, SPOT.y))   # --- rh1 seat --- on its pad on the new map
	return [[BANK, Vector2(c.x, c.z), "shop"]]   # the goods stall stands right next to it


static func height_offset(_x: float, _z: float) -> float:
	return 0.0


static func build(root: Node3D) -> void:
	if Settings.cl_shot == "ext_money_probe":
		return   # the free-ground check looks at the town without the bank in it
	MoneyBank.build(root)
	if MARKET_ON:
		var stall := MoneyStall.new()
		stall.name = "RanchGoodsStall"
		root.add_child(stall)
	var desk := MoneyDesk.new()
	desk.name = "MoneyDesk"
	root.add_child(desk)


## Which way the front door looks, as a flat direction.
static func out_dir() -> Vector3:
	return MapPlan.dir_from_today("bank_hq", Basis(Vector3.UP, FACE_YAW) * Vector3(0, 0, 1))   # --- rh1 seat --- world direction


## Where a player stands at the teller window (x, z).
static func door() -> Vector2:
	var o := Basis(Vector3.UP, FACE_YAW) * Vector3(0, 0, 1)
	var t := SPOT + Vector2(o.x, o.z) * (D * 0.5 + 1.0)
	var w := MapPlan.from_today("bank_hq", Vector3(t.x, 0.0, t.y))   # --- rh1 seat --- carried onto the pad on the new map
	return Vector2(w.x, w.z)


# ============================================================================== rules (pure, tested)
## Morning interest on a balance: whole cents, rounded DOWN (the bank keeps the fractions), capped.
static func interest_for(balance: int) -> int:
	if balance <= 0:
		return 0
	return mini(balance * INTEREST_BP / 10000, INTEREST_CAP)


## What a loan of `principal` costs back in total.
static func loan_total(principal: int) -> int:
	return principal + principal * LOAN_FEE_PCT / 100


## The morning payment for a total, rounded UP so the loan is always gone after LOAN_DAYS mornings.
static func daily_for(total: int) -> int:
	return (total + LOAN_DAYS - 1) / LOAN_DAYS


## The rules work on a small account dictionary: w = ranch wallet, s = savings, o = owed, d = daily.
## Each returns "" when it worked (and changed acct), or the reason it was refused (acct unchanged).
static func rule_deposit(acct: Dictionary, amount: int) -> String:
	if amount < 1:
		return "That is not an amount."
	if amount > int(acct.w):
		return "The ranch wallet does not hold %s." % Defs.money(amount)
	if int(acct.s) + amount > MAX_SAVINGS:
		return "The savings account is full (%s)." % Defs.money(MAX_SAVINGS)
	acct.w = int(acct.w) - amount
	acct.s = int(acct.s) + amount
	return ""


static func rule_withdraw(acct: Dictionary, amount: int) -> String:
	if amount < 1:
		return "That is not an amount."
	if amount > int(acct.s):
		return "The savings account only holds %s." % Defs.money(int(acct.s))
	acct.s = int(acct.s) - amount
	acct.w = int(acct.w) + amount
	return ""


static func rule_borrow(acct: Dictionary, principal: int) -> String:
	if not LOAN_STEPS.has(principal):
		return "Snowcap Savings only lends $250, $500 or $1,000."
	if int(acct.o) > 0:
		return "One small loan at a time - pay this one off first."
	acct.w = int(acct.w) + principal
	acct.o = loan_total(principal)
	acct.d = daily_for(int(acct.o))
	return ""


static func rule_repay(acct: Dictionary, amount: int) -> String:
	if int(acct.o) <= 0:
		return "There is no loan to pay."
	if amount < 1:
		return "That is not an amount."
	amount = mini(amount, int(acct.o))
	if amount > int(acct.w):
		return "The ranch wallet does not hold %s." % Defs.money(amount)
	acct.w = int(acct.w) - amount
	acct.o = int(acct.o) - amount
	if int(acct.o) == 0:
		acct.d = 0
	return ""


## One morning: interest on the savings first, then the loan payment - from the wallet, and when that is
## empty from the savings. What cannot be paid stays owed (no penalty). Returns {int, paid, miss}.
static func rule_morning(acct: Dictionary) -> Dictionary:
	var gain := interest_for(int(acct.s))
	gain = mini(gain, MAX_SAVINGS - int(acct.s))
	acct.s = int(acct.s) + maxi(gain, 0)
	var paid := 0
	var miss := 0
	if int(acct.o) > 0:
		var due := mini(maxi(int(acct.d), 1), int(acct.o))
		var from_w := clampi(due, 0, maxi(int(acct.w), 0))
		acct.w = int(acct.w) - from_w
		var from_s := clampi(due - from_w, 0, int(acct.s))
		acct.s = int(acct.s) - from_s
		paid = from_w + from_s
		miss = due - paid
		acct.o = int(acct.o) - paid
		if int(acct.o) <= 0:
			acct.o = 0
			acct.d = 0
	return {"int": maxi(gain, 0), "paid": paid, "miss": miss}


# ============================================================================== host
static func _acct() -> Dictionary:
	return {"w": Game.wallet, "s": savings, "o": owed, "d": daily}


static func _store(acct: Dictionary) -> void:
	var w := int(acct.w)
	savings = int(acct.s)
	owed = int(acct.o)
	daily = int(acct.d)
	if w != Game.wallet:
		Game.wallet = w
		Game._mark("econ")
	Game.ext_sync("money")


static func _note(kind: String, cents: int) -> void:
	history.append([Game.day, kind, cents])
	while history.size() > LOG_KEEP:
		history.pop_front()


## Host only. Requests: money_stall_put/take/price (see MoneyMarket), money_deposit [cents], money_withdraw [cents], money_borrow [cents], money_repay [cents].
static func handle(peer: int, action: String, args: Array) -> bool:
	if action.begins_with("money_stall_"):
		return MoneyMarket.handle(peer, action, args) if MARKET_ON else true
	if not action in ["money_deposit", "money_withdraw", "money_borrow", "money_repay"]:
		return false
	var amount := Game._int_arg(args, 0, 1, MAX_SAVINGS)
	if amount < 1:
		return true
	var p := Game._player_node(peer)
	var d := door()
	if p == null or Vector2(p.global_position.x, p.global_position.z).distance_to(d) > NEAR:
		Game._toast_to(peer, "Walk up to the %s teller window first." % BANK)
		return true
	var acct := _acct()
	var why := ""
	var who := Net.player_name(peer)
	match action:
		"money_deposit":
			why = rule_deposit(acct, amount)
			if why == "":
				_note("dep", amount)
				Game._announce("%s put %s into the ranch savings (now %s)." % [who, Defs.money(amount), Defs.money(int(acct.s))])
		"money_withdraw":
			why = rule_withdraw(acct, amount)
			if why == "":
				_note("wd", amount)
				Game._announce("%s took %s out of the ranch savings (left %s)." % [who, Defs.money(amount), Defs.money(int(acct.s))])
		"money_borrow":
			why = rule_borrow(acct, amount)
			if why == "":
				_note("loan", amount)
				Game._announce("%s borrowed %s from %s. %s comes off every morning." % [who, Defs.money(amount), BANK, Defs.money(int(acct.d))])
		"money_repay":
			var before := int(acct.o)
			why = rule_repay(acct, amount)
			if why == "":
				_note("pay", before - int(acct.o))
				Game._announce("%s paid %s off the %s loan.%s" % [who, Defs.money(before - int(acct.o)), BANK, " All paid!" if int(acct.o) == 0 else ""])
	if why != "":
		Game._toast_to(peer, why)
		return true
	_store(acct)
	return true


## Host: settle every morning that has not been settled yet (called when a new day starts, and polled).
static func settle_mornings() -> void:
	if paid_day <= 0:
		paid_day = Game.day
		return
	if Game.day <= paid_day:
		return
	var n := mini(Game.day - paid_day, CATCH_UP_DAYS)
	paid_day = Game.day
	var acct := _acct()
	var gain := 0
	var paid := 0
	var miss := 0
	for i in n:
		var r := rule_morning(acct)
		gain += int(r.int)
		paid += int(r.paid)
		miss = int(r.miss)
	if gain > 0:
		_note("int", gain)
	if paid > 0:
		_note("pay", paid)
	if miss > 0:
		_note("miss", miss)
	_store(acct)
	if gain > 0:
		Game._announce("%s: +%s interest on the ranch savings (now %s)." % [BANK, Defs.money(gain), Defs.money(savings)])
	if paid > 0:
		Game._announce("%s took this morning's loan payment: %s (left %s)." % [BANK, Defs.money(paid), Defs.money(owed)])
	if miss > 0:
		Game._announce("%s could not collect %s this morning - the ranch is short. It stays on the loan." % [BANK, Defs.money(miss)])


# ============================================================================== state
static func state() -> Dictionary:
	return {"s": savings, "o": owed, "d": daily, "p": paid_day, "h": history, "m": MoneyMarket.state()}


static func apply_state(d: Dictionary) -> void:
	savings = clampi(_num(d.get("s", 0)), 0, MAX_SAVINGS)
	owed = clampi(_num(d.get("o", 0)), 0, loan_total(LOAN_STEPS[LOAN_STEPS.size() - 1]))
	daily = clampi(_num(d.get("d", 0)), 0, owed)
	if owed > 0 and daily <= 0:
		daily = daily_for(owed)
	paid_day = clampi(_num(d.get("p", 0)), 0, 1000000)
	history = []
	var h: Variant = d.get("h", [])
	if h is Array:
		for row: Variant in h:
			if row is Array and (row as Array).size() == 3 and (row[1] is String) and String(row[1]) in ["dep", "wd", "int", "loan", "pay", "miss"]:
				history.append([clampi(_num(row[0]), 0, 1000000), String(row[1]), clampi(_num(row[2]), 0, MAX_SAVINGS)])
		while history.size() > LOG_KEEP:
			history.pop_front()
	var m: Variant = d.get("m", {})
	MoneyMarket.apply_state(m if m is Dictionary else {})


## A whole number from a save or the host (JSON brings numbers back as floats); 0 for anything else.
static func _num(v: Variant) -> int:
	if v is int:
		return v
	if v is float and is_finite(v):
		return int(v)
	return 0


# ============================================================================== checks
## Rule checks for the unit tests: an Array of failure texts, empty = pass.
static func selftest() -> Array:
	var f: Array = []
	# interest rounding and cap
	if interest_for(0) != 0 or interest_for(-500) != 0:
		f.append("money: interest on an empty or negative balance")
	if interest_for(199) != 0 or interest_for(200) != 1 or interest_for(10000) != 50 or interest_for(12345) != 61:
		f.append("money: interest is not rounded down to whole cents")
	if interest_for(MAX_SAVINGS) != INTEREST_CAP:
		f.append("money: interest cap missing")
	# deposit / withdraw never make money appear or go negative
	var a := {"w": 10000, "s": 0, "o": 0, "d": 0}
	if rule_deposit(a, 0) == "" or rule_deposit(a, -5) == "" or rule_deposit(a, 10001) == "":
		f.append("money: a bad deposit was accepted")
	if int(a.w) != 10000 or int(a.s) != 0:
		f.append("money: a refused deposit changed the account")
	if rule_deposit(a, 4000) != "" or int(a.w) != 6000 or int(a.s) != 4000:
		f.append("money: deposit sums wrong")
	if rule_withdraw(a, 4001) == "" or rule_withdraw(a, 0) == "":
		f.append("money: a bad withdrawal was accepted")
	if rule_withdraw(a, 4000) != "" or int(a.w) != 10000 or int(a.s) != 0:
		f.append("money: withdraw sums wrong")
	var full := {"w": 500, "s": MAX_SAVINGS - 100, "o": 0, "d": 0}
	if rule_deposit(full, 101) == "" or rule_deposit(full, 100) != "":
		f.append("money: savings limit wrong")
	# loans: only the listed sizes, one at a time, fee and daily payment exact
	var b := {"w": 0, "s": 0, "o": 0, "d": 0}
	if rule_borrow(b, 30000) == "" or rule_borrow(b, 0) == "" or rule_borrow(b, 1000000) == "":
		f.append("money: an unlisted loan size was accepted")
	if rule_borrow(b, 50000) != "" or int(b.w) != 50000 or int(b.o) != 55000 or int(b.d) != 11000:
		f.append("money: loan sums wrong (%s)" % str(b))
	if rule_borrow(b, 25000) == "":
		f.append("money: a second loan was accepted")
	if rule_repay(b, 60000) == "":
		f.append("money: repaid more than the wallet holds")
	if rule_repay(b, 0) == "" or rule_repay({"w": 100, "s": 0, "o": 0, "d": 0}, 50) == "":
		f.append("money: a bad repayment was accepted")
	# mornings: a 5-morning loan is gone after 5 mornings, never below zero, wallet first then savings
	var c := {"w": 0, "s": 0, "o": 0, "d": 0}
	rule_borrow(c, 25000)   # owes 27,500 = 5 x 5,500
	c.w = int(c.w) + 2500   # the ranch earned the fee meanwhile
	for i in 5:
		rule_morning(c)
	if int(c.o) != 0 or int(c.d) != 0 or int(c.w) != 0:
		f.append("money: loan not cleared after %d mornings (%s)" % [LOAN_DAYS, str(c)])
	var e := {"w": 3000, "s": 10000, "o": 11000, "d": 11000}
	var r := rule_morning(e)   # +50 interest, 3000 from wallet, 8000 from savings
	if int(r.int) != 50 or int(r.paid) != 11000 or int(r.miss) != 0 or int(e.w) != 0 or int(e.s) != 2050 or int(e.o) != 0:
		f.append("money: morning order wrong (%s %s)" % [str(r), str(e)])
	var g := {"w": 100, "s": 0, "o": 5000, "d": 2000}
	r = rule_morning(g)
	if int(r.paid) != 100 or int(r.miss) != 1900 or int(g.o) != 4900 or int(g.w) != 0 or int(g.s) != 0:
		f.append("money: a short morning went negative or lost the debt (%s %s)" % [str(r), str(g)])
	var neg := {"w": -500, "s": 0, "o": 1000, "d": 1000}
	rule_morning(neg)
	if int(neg.w) != -500 or int(neg.o) != 1000:
		f.append("money: a morning took money from an empty wallet")
	# total money never changes in deposit/withdraw round trips
	var t := {"w": 77777, "s": 3333, "o": 0, "d": 0}
	for amt in [1, 10, 999, 5000]:
		rule_deposit(t, amt)
		rule_withdraw(t, amt)
	if int(t.w) + int(t.s) != 77777 + 3333:
		f.append("money: round trips made or lost money")
	# bad saved / sent state is cleaned
	var keep := state()
	apply_state({"s": -50, "o": "lots", "d": 1e30, "p": NAN, "h": [[1, "dep", 5], ["x"], [2, "steal", 9], 7]})
	if savings != 0 or owed != 0 or daily != 0 or paid_day != 0 or history.size() != 1:
		f.append("money: bad state not cleaned (%s)" % str(state()))
	apply_state({"s": 1e12})
	if savings != MAX_SAVINGS:
		f.append("money: oversized savings not clamped")
	apply_state(keep)
	f.append_array(MoneyMarket.selftest())
	var big := MoneyMarket.rows.duplicate(true)
	for gi in MoneyMarket.MAX_ROWS:
		MoneyMarket.rows.append([MoneyMarket.goods()[gi], 99, 150, 999])
	if var_to_bytes(state()).size() > 2000:
		f.append("money: state too big (%d bytes)" % var_to_bytes(state()).size())
	MoneyMarket.rows = big
	return f


## Screenshot helper: `--shot ext_money` (or ext_money_anything).
static func shot(mode: String, main: Node, player: Node3D) -> void:
	await MoneyShots.run(mode, main, player)
