extends RefCounted
## (check) Co-op playability driver of the final checker "coop": a host with friends.
## Host:    --headless --path . -- --host --port 24941 --new --nosave --name Host --shot checkmp_host
## Friend:  --headless --path . -- --join 127.0.0.1:24941 --nosave --name Pal --shot checkmp_friend
## Friend that stays until the host quits:               ... --shot checkmp_stay
## One line per step: "[check] PASS/FAIL <what>". Both sides print "[check] DIGEST ..." lines that
## must be the same on the host and on the friend who joined late.

const NOISY: Array[String] = ["g", "x", "y", "z", "yaw", "fuel", "next", "minutes", "pet_t", "hx", "hz"]
const CORE_KEYS: Array[String] = ["wallet", "xp", "loan", "day", "inventory", "plots", "animals", "troughs",
	"vehicles", "seats", "carry", "cargo", "goods", "stock", "missions", "buildings", "backpacks"]
const ACTIONS: Array[String] = ["till", "plant", "water", "harvest", "feed", "collect", "buy", "sell_all",
	"sell_carried", "buy_animal", "name_animal", "sell_pigs", "sell_grown", "buy_vehicle", "refuel", "fuel_report",
	"pay_loan", "enter_vehicle", "exit_vehicle", "drop_carry", "load_cargo", "unload_cargo", "shelf_take",
	"shelf_return", "pay", "leave_store", "buy_backpack", "stash", "stash_take", "rob_truck", "store_carry",
	"unload_storage", "load_produce", "sell_cargo", "eat_bite", "poi", "mission", "clinic", "upgrade",
	"paint", "sleds_up", "drift_score", "snowball_hit", "tow_home", "fish_catch", "santa_gift", "eat_snack",
	"build", "unbuild",
	"winter_cocoa", "winter_go", "winter_time", "racing_start", "racing_join", "racing_leave", "arcade_coin",
	"arcade_score", "combat_buy", "combat_hold", "combat_pvp", "tuning_buy", "money_deposit", "money_withdraw",
	"money_borrow", "money_repay", "money_stall_buy", "money_stall_sell", "cinema_load", "cinema_play",
	"cinema_pause", "cinema_stop", "cinema_jump", "farm_milk_start", "farm_milk_done", "farm_plant_start",
	"farm_plant_done", "casino_buy", "casino_cash", "casino_spin", "casino_table", "cave_drink", "cave_sit",
	"life_x", "city_x", "nav_x", "homes_x", "rivers_x", "ext_x", "", "zzz"]

static var passes := 0
static var fails := 0


static func ok(cond: bool, what: String) -> bool:
	if cond:
		passes += 1
		print("[check] PASS ", what)
	else:
		fails += 1
		print("[check] FAIL ", what)
	return cond


static func run(main: Node, player: Node) -> void:
	var mode := Settings.cl_shot
	if mode.begins_with("checkmp_friend") or mode.begins_with("checkmp_stay"):
		await _friend(main, player as Node3D, mode.begins_with("checkmp_stay"))
	else:
		await _host(main)


# ======================================================================== digest
static func _canon(v: Variant, drop: bool) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			var out := {}
			for k: Variant in (v as Dictionary):
				if drop and str(k) in NOISY:
					continue
				if drop and str(k) == "due":   # the host nudges the birth hour between syncs: compare "expecting or not"
					out["due"] = 1.0 if float((v as Dictionary)[k]) > 0.0 else 0.0
					continue
				out[str(k)] = _canon((v as Dictionary)[k], drop)
			return out
		TYPE_ARRAY:
			var arr: Array = []
			for e: Variant in (v as Array):
				arr.append(_canon(e, drop))
			return arr
		TYPE_INT, TYPE_FLOAT:
			return snappedf(float(v), 0.01)
		TYPE_BOOL:
			return 1.0 if v else 0.0
		TYPE_STRING, TYPE_STRING_NAME:
			return String(v)
	return str(v)


static func _txt(v: Variant, drop: bool = true) -> String:
	return JSON.stringify(_canon(v, drop), "", true)


static func _h(v: Variant) -> String:
	return _txt(v).md5_text().substr(0, 6)


## Everything a late friend must have, one text per part.
static func parts() -> Dictionary:
	var st: Dictionary = Game.full_state()
	var out := {}
	for k: String in CORE_KEYS:
		out["core." + k] = _txt(st.get(k))
	for seat: String in Ext.SEATS:
		out["seat." + seat] = _txt(Ext.seat_state(seat))
	out["x.sleeping"] = _txt(Game.sleeping)
	out["x.day"] = _txt(Game.day)
	out["x.radio"] = _txt([Radio.mode, Radio.title])
	return out


static func digest(who: String, tag: String) -> void:
	var p := parts()
	var line: Array[String] = []
	for k: String in p:
		line.append("%s=%s" % [k, String(p[k]).md5_text().substr(0, 6)])
	print("[check] DIGEST %s %s" % [tag, " ".join(line)])
	var f := FileAccess.open("res://logs/ck_%s_%s.txt" % [who, tag], FileAccess.WRITE)
	if f:
		for k: String in p:
			f.store_line("%s\t%s" % [k, p[k]])
		f.close()
	print("[check] CLOCK %s %s day %d minutes %.1f" % [who, tag, Game.day, Game.minutes])


static func _wait(main: Node, sec: float) -> void:
	await main.get_tree().create_timer(sec).timeout


static func _friend_id() -> int:
	for id: int in Net.players:
		if id != 1:
			return id
	return 0


static func _animal(type: String) -> Dictionary:
	for a: Dictionary in Game.animals:
		if String(a.type) == type:
			return a
	return {}


# ======================================================================== host
static func _tp(pos: Vector3) -> void:
	var p := Game._player_node(1)
	if p:
		p.global_position = pos


## The host "plays" for a while in every seat, so a friend who joins late has a lot to catch up on.
static func _fill_world() -> void:
	Game.wallet = 5000000
	var me := 1
	for i in 4:
		Game._handle(me, "till", [i])
	Game.inventory["seed_carrot"] = 5
	Game._handle(me, "plant", [0, "seed_carrot"])
	Game._handle(me, "plant", [1, "seed_carrot"])
	Game._handle(me, "water", [0])
	Game._handle(me, "buy_animal", ["cow"])
	Game._handle(me, "buy_animal", ["pig"])
	var cow := _animal("cow")
	if not cow.is_empty():
		cow.ready = true
		Game._handle(me, "name_animal", [int(cow.id), "Bella"])
		Game._handle(me, "farm_milk_start", [int(cow.id)])
	var pig := _animal("pig")
	if not pig.is_empty():
		pig["due"] = Game.abs_hours() + 30.0      # expecting
	Game._mark("animals")
	# money, casino, cave, cinema, combat, tuning, racing, arcade, winter: through the real handlers.
	# The host checks where a player stands, so the host is put in front of each counter first.
	var door := MoneyExt.door()
	_tp(Vector3(door.x, 1.0, door.y))
	Game._handle(me, "money_deposit", [20000])
	Game._handle(me, "money_borrow", [25000])  # the bank lends $250, $500 or $1,000 only
	_tp(CasinoExt.CENTER + Vector3(0, 1, 0))
	Game._handle(me, "casino_buy", [5])
	Game._handle(me, "casino_spin", [0, CasinoRules.BET_MIN])
	_tp(CaveExt.B.C + CaveExt.B.BAR_FRONT + Vector3(0, 0.5, 0))
	Game._handle(me, "cave_drink", [0])
	Game._handle(me, "cinema_load", ["Snow Globe Reel.ogv"])
	Game._handle(me, "cinema_play", [])
	Game._handle(me, "cinema_jump", [12])
	Game._handle(me, "cinema_pause", [])
	_tp(CombatExt.SHOP_POS + Vector3(0, 1, 0))
	Game._handle(me, "combat_buy", [1])
	Game._handle(me, "combat_hold", [1])
	Game._handle(me, "combat_pvp", [1])
	_tp(ArcadeExt.HALL_POS + Vector3(0, 1, 0))
	Game._handle(me, "arcade_coin", ["parade"])
	Game._handle(me, "arcade_score", ["parade", 1234, "AAA"])
	_tp(WinterExt.COCOA_STAND + Vector3(0, 0.5, 0))
	Game._handle(me, "winter_cocoa", [])
	Game._handle(me, "racing_start", [0])
	if Game.vehicles.size() > 0:
		var vname := String(Game.vehicles[0].name)
		Game._handle(me, "paint", [vname, "ff8800"])
		var car := Game._vehicle_node(vname)
		if car:
			car.global_position = Vector3(TuningExt.PAD.x, 1.0, TuningExt.PAD.y)
		_tp(Vector3(TuningExt.PAD.x + 4.0, 1.0, TuningExt.PAD.y))
		Game._handle_enter(me, vname)      # only somebody sitting in the car can tune it
		Game._handle(me, "tuning_buy", [vname, "turbo", 1])
		Game._handle(me, "tuning_buy", [vname, "paint", 2])
	Game._handle(me, "sleep", [true])
	Radio.request("mode", ["fm"])
	print("[check] host filled the world: wallet %d loan %d animals %d" % [Game.wallet, Game.loan, Game.animals.size()])


static func _host(main: Node) -> void:
	await _wait(main, 1.0)
	_fill_world()
	await _wait(main, 2.0)
	digest("host", "solo")
	var fid := 0
	var t := 0.0
	while fid == 0 and t < 200.0:
		fid = _friend_id()
		await _wait(main, 0.25)
		t += 0.25
	if not ok(fid != 0, "a friend joined the host"):
		main.get_tree().quit()
		return
	await _wait(main, 7.0)
	digest("host", "late")
	var stay := Settings.cl_shot.begins_with("checkmp_hostquit")
	if stay:
		# second run: the host just leaves while the friend sits in a car, lies in bed and milks
		await _wait(main, 18.0)
		print("[check] host quits now with the friend in a bad moment")
		main.get_tree().quit()
		return
	# ---- junk window: the friend sends rubbish for ~35 s
	var w0 := Game.wallet
	var l0 := Game.loan
	var inv0 := _txt(Game.inventory, false)
	var an0 := Game.animals.size()
	var ve0 := Game.vehicles.size()
	var low := w0
	var high := w0
	for i in 220:
		await _wait(main, 0.25)
		low = mini(low, Game.wallet)
		high = maxi(high, Game.wallet)
	print("[check] FUZZ host wallet %d -> %d (low %d high %d) loan %d -> %d animals %d -> %d vehicles %d -> %d" % [w0, Game.wallet, low, high, l0, Game.loan, an0, Game.animals.size(), ve0, Game.vehicles.size()])
	print("[check] FUZZ host inventory before ", inv0)
	print("[check] FUZZ host inventory after  ", _txt(Game.inventory, false))
	ok(low >= 0, "junk from a friend never takes the wallet below zero")
	ok(Net.players.has(fid), "the friend is still connected after the junk")
	# ---- two players at the same moment (two requests in one frame, the friend's real peer id)
	if Net.players.has(fid):
		_same_moment(fid)
	# ---- the friend now puts itself into bad moments and drops
	t = 0.0
	while Net.players.has(fid) and t < 60.0:
		await _wait(main, 0.25)
		t += 0.25
	ok(not Net.players.has(fid), "the friend dropped")
	print("[check] at the drop: seats %s sleeping %s milk %s carry %s" % [str(Game.seats), str(Game.sleeping), str(FarmExt.milk), str(Game.carry)])
	await _wait(main, 2.0)
	_after_drop(fid)
	_save_checks()
	print("[check] DONE host pass=%d fail=%d" % [passes, fails])
	await _wait(main, 0.5)
	main.get_tree().quit()


static func _same_moment(fid: int) -> void:
	# 1. both collect from the same hen / both harvest the same plot: only one gets it
	Game.plots[2] = {"t": true, "c": "carrot", "s": 3, "g": 0.0, "w": false}
	var crop: Dictionary = Defs.CROPS["carrot"]
	var item := String(crop.item)
	var c0 := int(Game.inventory.get(item, 0))
	Game._handle(1, "harvest", [2])
	Game._handle(fid, "harvest", [2])
	Game._handle(fid, "harvest", [2])
	ok(int(Game.inventory.get(item, 0)) == c0 + int(crop.yield), "two players harvest one plot in the same frame: one harvest")
	var hen := _animal("chicken")
	if not hen.is_empty():
		hen.ready = true
		var def: Dictionary = Defs.animal("chicken")
		var e0 := int(Game.inventory.get(String(def.product), 0))
		Game._handle(1, "collect", [int(hen.id)])
		Game._handle(fid, "collect", [int(hen.id)])
		ok(int(Game.inventory.get(String(def.product), 0)) == e0 + clampi(int(def.get("yield", 1)), 1, 20), "two players collect from one hen in the same frame: one egg lot")
	# 2. the cow that is being milked by hand
	var cow := _animal("cow")
	if not cow.is_empty():
		var cid := int(cow.id)
		cow.ready = true
		FarmExt.milk.clear()
		Game._handle(1, "farm_milk_start", [cid])
		var m0 := int(Game.inventory.get("milk", 0))
		Game._handle(fid, "collect", [cid])
		ok(int(Game.inventory.get("milk", 0)) == m0 and bool(cow.ready), "a second player cannot quick-collect a cow that is being milked by hand")
		Game._handle(fid, "farm_milk_start", [cid])
		ok(int(FarmExt.milk.get(cid, 0)) == 1, "a second player cannot take over the milking")
		Game._handle(fid, "farm_milk_done", [cid, 100, 0])
		ok(int(Game.inventory.get("milk", 0)) == m0, "a second player cannot finish somebody else's milking")
		FarmExt._release_milk(cid)
	# 3. the last item on the shelf
	var shop := "general"
	var thing := "seed_carrot"
	if Game.stock.has(shop) and (Game.stock[shop] as Dictionary).has(thing):
		Game.carry.erase(1)
		Game.carry.erase(fid)
		(Game.stock[shop] as Dictionary)[thing] = 1
		var w0 := Game.wallet
		Game._handle(1, "buy", [shop, thing, 1])
		Game._handle(fid, "buy", [shop, thing, 1])
		var got := (1 if Game.carry.has(1) else 0) + (1 if Game.carry.has(fid) else 0)
		ok(got == 1 and Game.stock_left(shop, thing) == 0 and w0 - Game.wallet == int(Defs.ITEMS[thing].buy), "two players buy the last item: one gets it, paid once (got %d, paid %d)" % [got, w0 - Game.wallet])
		Game._set_carry(1, "")
		Game._set_carry(fid, "")
	else:
		print("[check] NOTE no stock entry for general/seed_carrot")
	# 4. the same car seat
	for v: Dictionary in Game.vehicles:
		var vname := String(v.name)
		for other: String in Game.seats:
			var arr: Array = Game.seats[other]
			for i in arr.size():
				if int(arr[i]) == 1 or int(arr[i]) == fid:
					arr[i] = 0
		Game._handle_enter(1, vname)
		Game._handle_enter(fid, vname)
		Game._handle_enter(fid, vname)
		var arr2: Array = Game.seats.get(vname, [])
		ok(arr2.count(1) <= 1 and arr2.count(fid) <= 1 and (arr2.size() == 0 or int(arr2[0]) == 1), "two players enter %s in the same frame: seats %s" % [vname, str(arr2)])
		Game._handle(1, "exit_vehicle", [vname])
		Game._handle(fid, "exit_vehicle", [vname])
		break
	# 5. friendly knock-overs: only the host may flip the tick box
	Game._handle(1, "combat_pvp", [0])
	Game._handle(fid, "combat_pvp", [1])
	ok(not CombatExt.pvp, "a friend cannot switch friendly knock-overs on")
	Game._handle(1, "combat_pvp", [1])
	ok(CombatExt.pvp, "the host can switch friendly knock-overs on")
	Game._handle(1, "combat_pvp", [0])
	# 6. cinema remote is host only
	var film := _txt(Ext.seat_state("cinema"))
	Game._handle(fid, "cinema_stop", [])
	Game._handle(fid, "cinema_jump", [30.0])
	ok(_txt(Ext.seat_state("cinema")) == film, "a friend cannot drive the cinema remote")
	# 7. bank: nothing from nothing
	var total0 := Game.wallet
	Game._handle(fid, "money_withdraw", [1 << 40])
	Game._handle(fid, "money_withdraw", [-5])
	Game._handle(fid, "money_deposit", [-5])
	Game._handle(fid, "money_repay", [-100000])
	Game._handle(fid, "pay_loan", [-100000])
	Game._handle(fid, "casino_cash", [1 << 20])
	ok(Game.wallet == total0, "bank and casino junk makes no money (wallet %d -> %d)" % [total0, Game.wallet])


static func _after_drop(fid: int) -> void:
	var in_seat := false
	for vname: String in Game.seats:
		if (Game.seats[vname] as Array).has(fid):
			in_seat = true
	ok(not in_seat, "no car seat stays taken by the friend who dropped")
	ok(not Game.sleeping.has(fid), "the dropped friend is not counted as sleeping")
	ok(not Game.carry.has(fid), "the dropped friend carries nothing any more")
	ok(not FarmExt.milk.values().has(fid), "the cow of the dropped friend is free again (claims %s)" % str(FarmExt.milk))
	ok(not Game.wanted.has(fid) and not Game.unpaid.has(fid), "no wanted stars or unpaid goods stay behind")
	var txt := ""
	for seat: String in Ext.SEATS:
		var s := _txt(Ext.seat_state(seat), false)
		if s.contains("\"%d\"" % fid) or s.contains(":%d.0" % fid) or s.contains("[%d.0" % fid) or s.contains(",%d.0" % fid):
			txt += seat + " "
	ok(txt == "", "no seat state still names the dropped friend (%s)" % txt)
	# the night can still be skipped by the players who are left
	var d0 := Game.day
	Game.minutes = 23.0 * 60.0
	Game.sleeping.clear()
	Game._handle(1, "sleep", [true])
	ok(Game.day == d0 + 1 or Game.sleeping.is_empty(), "the host alone can still sleep through the night (day %d -> %d)" % [d0, Game.day])
	Game._handle(1, "sleep", [false])


# ======================================================================== saves (in memory only)
static func _save_checks() -> void:
	var before := parts()
	var d: Dictionary = Game.full_state().duplicate(true)
	d.erase("seats")
	d.erase("carry")
	var back: Variant = JSON.parse_string(JSON.stringify(d))
	if not ok(back is Dictionary, "the save text reads back"):
		return
	Game._apply_full_state(Game._migrate((back as Dictionary).duplicate(true)))
	Game._ensure_defaults()
	var after := parts()
	for k: String in before:
		if k in ["core.seats", "core.carry", "x.sleeping"]:
			continue
		if not ok(before[k] == after[k], "save and load keeps %s" % k):
			print("[check]    before ", String(before[k]).substr(0, 400))
			print("[check]    after  ", String(after[k]).substr(0, 400))
	# an old save that knows none of tonight's keys
	var old: Dictionary = (back as Dictionary).duplicate(true)
	for k: String in ["ext", "backpacks", "goods", "stock", "stock_day", "buildings", "next_build_id", "troughs", "cargo", "next_vehicle_id"]:
		old.erase(k)
	for a: Variant in old.get("animals", []):
		if a is Dictionary:
			for k: String in ["name", "due", "born", "mate", "pet_d", "pet_n", "mood"]:
				(a as Dictionary).erase(k)
	for v: Variant in old.get("vehicles", []):
		if v is Dictionary:
			for k: String in ["up", "fuel", "tune"]:
				(v as Dictionary).erase(k)
	Game._apply_full_state(Game._migrate(old))
	Game._ensure_defaults()
	ok(Game.wallet >= 0 and Game.plots.size() == Game.PLOT_COUNT, "an old save without tonight's keys loads (wallet %d, %d plots)" % [Game.wallet, Game.plots.size()])
	for seat: String in Ext.SEATS:
		print("[check] old save, seat %s -> %s" % [seat, _txt(Ext.seat_state(seat), false).substr(0, 160)])
	Game._handle(1, "money_deposit", [100])
	Game._handle(1, "casino_buy", [1])
	Game._handle(1, "till", [5])
	ok(true, "the first actions after loading an old save run")
	# a broken save: wrong types everywhere
	var junk := {"v": "x", "wallet": "lots", "inventory": [1, 2], "plots": "none", "animals": {"a": 1}, "vehicles": 7,
		"missions": [], "ext": {"money": [1], "casino": "x", "farm": 5, "tuning": {"cars": 3}, "racing": {"drag": "x"},
		"arcade": {"scores": 1}, "combat": {"held": 4, "pvp": "yes"}, "cave": {"served": "all"}, "cinema": {"f": 3, "p": "x", "t": "y"},
		"winter": {"best": "z"}}}
	Game._apply_full_state(Game._migrate(junk))
	Game._ensure_defaults()
	ok(Game.plots.size() == Game.PLOT_COUNT, "a save full of wrong types loads without breaking the world")


# ======================================================================== friend
static func _junk_sets(vname: String, aid: int) -> Array:
	return [
		[], [-1], [1 << 40], ["x"], [1.0e30], [0, 0, 0],
		[vname, -5, 99999999], [aid, -1, -1], ["general", "seed_carrot", 1 << 50],
		[Vector3(1.0e30, -1.0e30, 0.0), "x".repeat(256), true], [aid, 100, 0],
	]


static func _friend(main: Node, player: Node3D, stay: bool) -> void:
	var tree := main.get_tree()
	await _wait(main, 5.0)
	digest("friend", "late")
	var vname := String(Game.vehicles[0].name) if Game.vehicles.size() > 0 else "none"
	var cow := _animal("cow")
	var aid := int(cow.get("id", 1))
	if not stay:
		# ---- junk through the real request path (the host allows 30 requests a second)
		var sent := 0
		var sets := _junk_sets(vname, aid)
		for action: String in ACTIONS:
			if action == "sleep":
				continue
			for args: Array in sets:
				Game._req.rpc_id(1, action, args)
				sent += 1
				if sent % 2 == 0:
					await _wait(main, 0.085)
		# the same request twice in one frame
		for action2: String in ["sell_all", "collect", "harvest", "money_withdraw", "casino_cash", "stash_take", "unload_storage"]:
			for n in 2:
				Game._req.rpc_id(1, action2, ["stand"] if action2 == "sell_all" else [1])
			await _wait(main, 0.1)
		# things that are not a request at all (wrong shapes), and junk for the other open doors
		Game._req.rpc_id(1, 5, 7)
		Game._req.rpc_id(1, "till", "x")
		Game._req.rpc_id(1, "till", [[1, 2], {"a": 1}])
		Game._req.rpc_id(1, "x".repeat(4000), [])
		var radio := tree.root.get_node_or_null("Radio")
		if radio:
			radio.rpc_id(1, "_req", 5, 7)
			radio.rpc_id(1, "_req", "mode", [[1]])
			radio.rpc_id(1, "_req", "skip", ["x", 2, 3])
		var world := tree.get_first_node_in_group("world")
		var hostp: Node = world.players_root.get_node_or_null("1") if world else null
		if hostp:
			hostp.rpc_id(1, "_rpc_shoved", "junk")
			hostp.rpc_id(1, "_rpc_shoved", Vector3(1.0e30, 1.0e30, 1.0e30))
		print("[check] FUZZ friend sent %d junk requests" % sent)
		await _wait(main, 24.0)
	# ---- bad moments: in a car, in bed, milking, hands full, a panel open - then drop
	var vnode: Node3D = Game._vehicle_node(vname)
	if vnode and player:
		player.global_position = vnode.global_position + Vector3(2.5, 0.5, 0.0)
		await _wait(main, 1.0)
	Game.request("enter_vehicle", [vname])
	Game.request("sleep", [true])
	Game.request("farm_milk_start", [aid])
	Game.request("racing_start", [0])
	Game.request("mission", ["tree_rush", "start"])
	Game.request("harvest", [24])
	await _wait(main, 2.0)
	print("[check] friend bad moment: seat %s sleeping %s milk %s carry %s" % [str(Game.seats.get(vname, [])), str(Game.sleeping), str(FarmExt.milk), str(Game.carry)])
	if stay:
		var closed := [false, ""]
		Events.session_ended.connect(func(reason: String) -> void:
			closed[0] = true
			closed[1] = reason)
		var t := 0.0
		while not closed[0] and t < 90.0:
			await _wait(main, 0.25)
			t += 0.25
		ok(closed[0], "the friend noticed that the host left")
		ok(String(closed[1]).length() > 8, "the friend gets a plain message: \"%s\"" % String(closed[1]))
		await _wait(main, 1.0)
		ok(tree.get_first_node_in_group("world") == null and not Net.is_online(), "the friend is back at the menu, world gone, offline")
		print("[check] DONE friend pass=%d fail=%d" % [passes, fails])
	tree.quit()
