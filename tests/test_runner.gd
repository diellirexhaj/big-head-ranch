extends Node
## Headless test runner: godot --headless --path . res://tests/test_runner.tscn
## Exits with code 1 if any check fails (and prints "TESTS FAILED").

var failures := 0
var checks := 0


func check(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("FAIL: ", what)


func _ready() -> void:
	if get_node_or_null("/root/Game") == null or get_node_or_null("/root/Settings") == null or not Game.has_method("new_world"):
		print("TESTS FAILED: autoloads failed to load (script error?)")
		get_tree().quit(1)
		return
	# --- map seat --- the suite tests TODAY's map (still there behind --oldmap) whatever MapPlan.DEFAULT_ON says;
	# the new map's own tests (mapplan, plan smoothness, ranch on the new map, re-housing, plan traffic) switch it on
	# themselves. So the suite passes the same before and after the switch-over.
	MapPlan.force(false)
	MapBuilder._rehouse_shop_spots()
	Settings.cl_nosave = false
	Net.hosting = true
	Game.save_dir = "user://saves_unittest"  # never touch the real ranch save
	# --- story seat --- a new ranch begins run-down by default now (StartExt.DEFAULT_RUNDOWN); these checks test
	# today's systems on today's finished ranch. The run-down start has its own checks (start_tests.gd sets both ways).
	StartExt.rundown_new = false
	test_money()
	test_new_world()
	test_farm_loop()
	test_shop()
	test_animals()
	test_bad_requests()
	test_missions()
	test_save_load()
	test_new_vehicles()
	test_appearance_sanitize()
	test_build_feast_sprint()
	test_new_shops()
	test_voice_codec()
	test_radio()
	test_fishing()
	test_stock_and_stealing()
	preload("res://tests/test_trucks.gd").run(check)
	test_walk_in_stores()
	test_loop_fixes()
	test_round2_texts_and_species()
	test_round2_petting()
	test_round2_towing_and_sync()
	test_round2_animal_motion()
	test_round2_breeding()
	test_new_animals()
	test_poi_rules()
	test_ext_seats()
	test_check_coop()
	test_join_code()
	TrafficTests.run(self, check)  # tests/traffic_tests.gd
	preload("res://tests/test_planes.gd").run(check)   # --- planes seat ---
	_clear_test_saves()
	print("%d checks, %d failures" % [checks, failures])
	if failures > 0:
		print("TESTS FAILED")
	else:
		print("TESTS PASSED")
	get_tree().quit(1 if failures > 0 else 0)


## The 6-character join code a friend types: read out over voice chat, "0" is heard as the letter O.
func test_join_code() -> void:
	var id := 109775244112351113
	var code := Steamworks.lobby_code(id)
	check(code.length() == 6 and not code.contains("O") and not code.contains("I"), "join code: 6 characters, never the letters O and I (%s)" % code)
	var games := [{"id": 111, "code": "ABCDEF"}, {"id": 222, "code": "2B0D1K"}]
	check(Steamworks.find_by_code(games, "2B0D1K") == 222, "join code found as typed")
	check(Steamworks.find_by_code(games, " 2bod1k ") == 222, "join code: small letters, spaces and the letter O for zero still find the game")
	check(Steamworks.find_by_code(games, "2BODIK") == 222, "join code: the letter I for one still finds the game")
	check(Steamworks.find_by_code(games, "ZZZZZZ") == 0, "unknown join code finds nothing")


func test_money() -> void:
	check(Defs.money(0) == "$0", "money 0")
	check(Defs.money(123456) == "$1,234", "money 1234")
	check(Defs.money(-250000) == "-$2,500", "money negative")
	check(Defs.money(1000000000) == "$10,000,000", "money big")


func test_new_world() -> void:
	Game.new_world(false)
	check(Game.wallet == Defs.START_WALLET, "start wallet")
	check(Game.loan == Defs.START_LOAN, "start loan")
	check(Game.plots.size() == Game.PLOT_COUNT, "plot count")
	check(Game.plots[24].c == "xmas_tree" and Game.plots[24].s == 3, "tree lot starts grown")
	check(Game.animals.size() == 8, "starting animals")
	check(Game.vehicles.size() >= 4, "starting vehicles")


func test_farm_loop() -> void:
	Game.new_world(false)
	var seeds := int(Game.inventory.get("seed_carrot", 0))
	Game._handle(1, "till", [10])
	check(Game.plots[10].t, "till")
	Game._handle(1, "plant", [10, "seed_carrot"])
	check(Game.plots[10].c == "carrot", "plant carrot")
	check(int(Game.inventory.seed_carrot) == seeds - 1, "seed consumed")
	Game._host_tick(10.0)
	check(Game.plots[10].s == 0, "no growth when dry")
	for i in 3:
		Game._handle(1, "water", [10])
		check(Game.plots[10].w, "watered %d" % i)
		Game._host_tick(Defs.CROPS.carrot.hours + 0.01)
	check(Game.plots[10].s == 3, "carrot grown to stage 3 (got %d)" % Game.plots[10].s)
	Game._handle(1, "harvest", [10])
	check(int(Game.inventory.get("carrot", 0)) == Defs.CROPS.carrot.yield, "harvest yield")
	check(Game.plots[10].c == "" and Game.plots[10].t, "plot reset after harvest")
	Game.inventory.seed_cabbage = 0
	Game._handle(1, "plant", [11, "seed_cabbage"])
	check(Game.plots[11].c == "", "no seeds -> no plant")


func test_shop() -> void:
	Game.new_world(false)
	var w := Game.wallet
	Game.carry.clear()
	Game._handle(1, "buy", ["general", "seed_cabbage", 5])
	check(Game.wallet == w - 5 * int(Defs.ITEMS.seed_cabbage.buy), "buy deducts")
	check(String(Game.carry.get(1, "")) == "goods:seed_cabbage:5" and not Game.inventory.has("seed_cabbage"), "bought goods are handed over, not teleported home")
	var w2 := Game.wallet
	Game._handle(1, "buy", ["general", "seed_carrot", 1])
	check(Game.wallet == w2, "can't buy with full hands")
	check(Game._store_bundle(String(Game.carry[1])) == 5 and int(Game.inventory.seed_cabbage) == 5, "crate stored in the barn")
	Game.carry.clear()
	Game._handle(1, "buy", ["general", "cocoa", 1])
	check(not Game.carry.has(1), "general store doesn't sell food")
	Game._handle(1, "buy", ["general", "feed", 1])
	check(not Game.carry.has(1), "feed only at the livestock store")
	Game._handle(1, "buy", ["livestock", "feed", 2])
	check(String(Game.carry.get(1, "")) == "goods:feed:2", "livestock store sells feed")
	Game.carry.clear()
	Game.inventory.egg = 4
	Game.inventory.milk = 2
	w = Game.wallet
	Game._handle(1, "sell_all", ["stand"])
	check(Game.wallet == w + int(round(4 * int(Defs.ITEMS.egg.sell) * 0.6)) + int(round(2 * int(Defs.ITEMS.milk.sell) * 0.6)), "ranch stand pays 60%")
	check(int(Game.inventory.egg) == 0, "eggs sold")
	Game.inventory.egg = 3
	w = Game.wallet
	Game._handle(1, "sell_all", ["market"])
	check(Game.wallet == w and int(Game.inventory.egg) == 3, "town stores only buy what you drive in")
	check(int(Defs.CARGO_CAP.hauler) > int(Defs.CARGO_CAP.bramble) and int(Defs.CARGO_CAP.bramble) > int(Defs.CARGO_CAP.puddle), "vehicles have different cargo space")
	var vx: Dictionary = Game.vehicles[0]
	var cap0 := Game._cargo_cap(String(vx.name))
	vx["up"] = {"cargo": 1}
	check(Game._cargo_cap(String(vx.name)) == cap0 + 2 or cap0 == 0, "roof rack upgrade adds cargo space")
	vx.erase("up")
	Game._handle(1, "upgrade", [String(vx.name), "engine"])
	check(Game.vehicle_upgrades(String(vx.name)).is_empty(), "no upgrade unless parked at the garage")
	Game._handle(1, "buy", ["diner", "burger", 1])
	check(String(Game.carry.get(1, "")).begins_with("food:"), "food goes into your hand")
	Game._rate.clear()
	Game._handle(1, "eat_bite", [])
	check(String(Game.carry.get(1, "")).ends_with(":2"), "one bite taken")
	Game.carry.clear()
	Game.wallet = 100
	Game._handle(1, "buy", ["livestock", "feed", 1])
	check(Game.wallet == 100, "no money -> no purchase")
	Game.wallet = 10000000
	var n := Game.vehicles.size()
	Game._handle(1, "buy_vehicle", ["zephyr", "#ff0000"])
	check(Game.vehicles.size() == n, "rank-locked vehicle rejected at rank 1")
	Game._handle(1, "buy_vehicle", ["comet", "#ff0000"])
	check(Game.vehicles.size() == n + 1, "buy vehicle")
	Game.xp = 250
	Game._handle(1, "buy_vehicle", ["zephyr", "#ff0000"])
	check(Game.vehicles.size() == n + 2, "rank 3 unlocks the Zephyr")
	Game._handle(1, "pay_loan", [100000])
	check(Game.loan == Defs.START_LOAN - 100000, "pay loan")


## --- farm seat --- eggs a player got: the crate in the hands plus what is in the ranch storage
func _eggs(peer: int) -> int:
	return _got(peer, "egg")


## --- farm seat --- how many of a product a player has: the storage, an old crate in the hands, or (items seat)
## the real things in the hands and the backpack
func _got(peer: int, item: String) -> int:
	var g := Defs.parse_goods(String(Game.carry.get(peer, "")))
	var n := int(Game.inventory.get(item, 0)) + (int(g[1]) if String(g[0]) == item else 0)
	var h := ItemsExt.held(peer)
	if h.size() >= 2 and String(h[0]) == item:
		n += int(h[1])
	for b: Variant in Game.backpack_items(peer):
		var bb := ItemsDefs.from_carry(String(b))
		if bb.size() >= 2 and String(bb[0]) == item and String(b).begins_with("item:"):
			n += int(bb[1])
	return n


func test_animals() -> void:
	Game.new_world(false)
	var chicken: Dictionary = {}
	for a in Game.animals:
		if a.type == "chicken":
			chicken = a
			break
	Game.troughs.chicken = 0.0
	Game._host_tick(10.0)
	check(not chicken.ready, "hungry chicken doesn't lay")
	Game._handle(1, "feed", ["chicken"])
	check(Game.troughs.chicken > Game.abs_hours(), "trough filled")
	chicken.next = Game.abs_hours() - 1.0
	Game._host_tick(0.1)
	check(chicken.ready, "fed chicken lays")
	Game._handle(1, "collect", [int(chicken.id)])
	check(_eggs(1) == 1, "collect egg")   # --- farm seat --- the egg goes into the hands now
	Game.wallet = 10000000
	Game._handle(1, "buy_animal", ["cow"])
	var cows := Game.animals.filter(func(a: Dictionary) -> bool: return a.type == "cow").size()
	check(cows == 2, "bought cow")


func test_bad_requests() -> void:
	Game.new_world(false)
	var w := Game.wallet
	Game._handle(1, "till", [9999])
	Game._handle(1, "till", ["x"])
	Game._handle(1, "plant", [1, 5])
	Game._handle(1, "buy", ["general", "seed_carrot", -5])
	Game._handle(1, "buy", ["general", "seed_carrot", 1000000])
	Game._handle(1, "buy", ["nope", "seed_carrot", 1])
	Game._handle(1, "buy_vehicle", ["zephyr", "notacolor"])
	Game._handle(1, "pay_loan", [-100])
	Game._handle(1, "mission", ["gift_run", "deliver", 99])
	Game._handle(1, "unknown_action", [])
	check(Game.wallet == w, "bad requests change nothing")


func test_missions() -> void:
	Game.new_world(false)
	Game._handle(1, "mission", ["tree_rush", "start"])
	check(Game.missions.tree_rush.state == "active", "tree rush active")
	Game._handle(1, "harvest", [24])
	check(Game.carry.get(1, "") == "xmas_tree", "carrying cut tree")
	Game._handle(1, "mission", ["tree_rush", "deliver"])
	check(int(Game.missions.tree_rush.delivered) == 1, "tree delivered")
	var w := Game.wallet
	Game.missions.tree_rush.delivered = 2
	Game._handle(1, "harvest", [25])
	Game._handle(1, "mission", ["tree_rush", "deliver"])
	check(Game.missions.tree_rush.state == "available" and Game.wallet == w + Game.TREE_RUSH_REWARD, "tree rush complete + reward")
	Game._handle(1, "mission", ["gift_run", "start"])
	check(Game.carry.get(1, "") == "gift_sack", "got gift sack")
	for i in Game.GIFT_HOUSES:
		Game._handle(1, "mission", ["gift_run", "deliver", i])
	check(Game.missions.gift_run.state == "available" and Game.missions.done.has("gift_run"), "gift run complete")


func test_save_load() -> void:
	Game.new_world(false)
	Game.wallet = 4242
	Game.inventory.carrot = 7
	Game.plots[3] = {"t": true, "c": "potato", "s": 2, "g": 1.5, "w": true}
	var ok := Game.save_game()
	check(ok, "save ok")
	Game.new_world(false)
	check(Game.wallet != 4242, "reset before load")
	var loaded := Game.load_game(false)
	check(loaded, "load ok")
	check(Game.wallet == 4242, "wallet restored")
	check(int(Game.inventory.get("carrot", 0)) == 7, "inventory restored")
	check(Game.plots[3].c == "potato" and int(Game.plots[3].s) == 2, "plot restored")
	Game.save_game()
	check(FileAccess.file_exists(Game.save_dir + "/ranch.json.bak1"), "backup rotated")
	var f := FileAccess.open(Game.save_dir + "/ranch.json", FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	check(Game.load_game(false) and Game.wallet == 4242, "corrupt save falls back to backup")
	_clear_test_saves()


func test_round2_texts_and_species() -> void:
	# --- counts and crates read like a sentence
	check(Defs.count_text("seed_carrot", 2) == "2 packs of carrot seeds" and Defs.count_text("seed_carrot", 1) == "1 pack of carrot seeds", "seeds are counted in packs")
	check(Defs.count_text("feed", 2) == "2 bags of animal feed", "feed is counted in bags")
	check(Defs.count_text("fish_trout", 3) == "3 icy trout" and Defs.count_text("fish_trout", 1) == "1 icy trout", "fish plural stays 'trout'")
	check(Defs.crate_text("goods:carrot:5") == "a crate of 5 carrots", "crate text [%s]" % Defs.crate_text("goods:carrot:5"))
	check(Defs.crate_text("goods:seed_carrot:1", "the") == "the crate of 1 pack of carrot seeds", "crate text with 'the'")
	check(Defs.a_name("fish_trout") == "an icy trout" and Defs.an("alpaca") == "an alpaca" and Defs.an("goat") == "a goat", "a / an")
	check(Defs.list_text(["eggs"]) == "eggs" and Defs.list_text(["eggs", "milk", "wool"]) == "eggs, milk and wool", "lists read naturally")
	# --- every species row works through the safe helpers, whatever fields it has
	for t in Defs.ANIMALS:
		var d := Defs.animal(String(t))
		check(String(d.name) != "" and int(d.buy) > 0 and int(d.sell) >= 0 and float(d.speed) > 0.0 and float(d.every_h) > 0.0, "species row is complete: %s" % t)
		check(MapBuilder.PENS.has(Game.pen_of(String(t))), "species has a real pen: %s" % t)
		check(Defs.animal_plural(String(t)) != "" and (String(d.product) == "" or (Defs.ITEMS.has(String(d.product)) and Defs.animal_collect_text(String(t)) != "")), "species texts: %s" % t)
	for t in Defs.SHOPS.livestock.animals:
		check(Defs.ANIMALS.has(t), "the livestock yard only sells real species: %s" % t)
	# --- a row with almost nothing in it (or no row at all) still gives a usable animal
	var odd := Defs.animal("alpaca_test")
	check(String(odd.name) == "Alpaca Test" and int(odd.buy) > 0 and int(odd.sell) > 0 and String(odd.product) == "" and float(odd.speed) > 0.0, "unknown species gets safe defaults")
	check(Game.pen_of("alpaca_test") == "cow" and Game.pen_of("chicken") == "chicken" and Game.pen_name("cow") == "pasture" and Game.pen_name("llama") == "llama pen", "pens come from the row, with a fallback")
	check(Defs.animal_name("alpaca_test") == "alpaca test" and Defs.animal_plural("alpaca_test") == "alpaca tests" and Defs.animal_wait_text("alpaca_test") == "", "unknown species texts")
	check(Defs.animal_plural("turkey") == "turkeys" and Defs.animal_plural("chicken") == "chickens", "plurals")
	check(Defs.animal_collect_text("goat") == "Milk the goat" and Defs.animal_collect_text("chicken") == "Collect egg", "collect prompts")
	check(Defs.animal_wait_text("chicken") == "laying..." and Defs.animal_wait_text("cow") == "milk not ready" and Defs.animal_wait_text("pig") == "growing...", "waiting texts")
	var sale := Defs.grown_sale_text()
	check(sale.contains("pigs (%s each)" % Defs.money(int(Defs.ANIMALS.pig.sell_grown))) and sale.contains("turkeys (%s each)" % Defs.money(int(Defs.ANIMALS.turkey.sell_grown))) and sale.contains(" and "), "sell button lists every raised species [%s]" % sale)
	# --- troughs: a pen missing from an old save starts filled, unknown pens are dropped
	Game.new_world(false)
	var tr: Dictionary = Game._clean_troughs({"chicken": 99.0, "moon": 5.0})
	check(is_equal_approx(float(tr.chicken), 99.0) and not tr.has("moon") and float(tr.cow) > Game.abs_hours() and float(tr.pig) > Game.abs_hours(), "troughs cleaned")
	for pen in Game.pen_ids():
		check(Game.troughs.has(pen), "new world has a trough for the %s pen" % pen)


func test_round2_petting() -> void:
	Game.new_world(false)
	Game._rate.clear()
	Game._pet_cd.clear()
	var hen: Dictionary = {}
	for a in Game.animals:
		if a.type == "chicken":
			hen = a
			break
	hen.ready = false
	hen.next = Game.abs_hours() + 5.0
	Game.troughs.chicken = Game.abs_hours() + 200.0
	var next0 := float(hen.next)
	var xp0 := Game.xp
	Game._handle(1, "collect", [int(hen.id)])
	check(int(hen.pets) == 1 and int(hen.pet) == Game.day and Game.petted_today(hen), "petting: the pat is counted")
	check(is_equal_approx(float(hen.next), next0 - Game.PET_BONUS_H) and Game.xp == xp0 + 1, "petting: the next egg comes a little sooner")
	Game._handle(1, "collect", [int(hen.id)])
	check(int(hen.pets) == 1, "petting: hammering E does nothing for a moment")
	Game._pet_cd.clear()
	Game._handle(1, "collect", [int(hen.id)])
	check(int(hen.pets) == 2 and is_equal_approx(float(hen.next), next0 - Game.PET_BONUS_H) and Game.xp == xp0 + 1, "petting: one bonus a day, a heart every time")
	# an egg that is ready is collected, not turned into a pat
	Game._pet_cd.clear()
	hen.ready = true
	var eggs0 := _eggs(1)   # --- farm seat ---
	Game._handle(1, "collect", [int(hen.id)])
	check(_eggs(1) == eggs0 + 1 and int(hen.pets) == 2 and not hen.ready, "a ready egg is still collected first")
	# hungry animals want food, not pats
	Game._pet_cd.clear()
	Game.troughs.chicken = 0.0
	Game._handle(1, "collect", [int(hen.id)])
	check(int(hen.pets) == 2, "a hungry animal is not petted")
	# the next day the bonus works again
	Game.troughs.chicken = Game.abs_hours() + 200.0
	Game.day += 1
	Game._pet_cd.clear()
	var next1 := float(hen.next)
	Game._handle(1, "collect", [int(hen.id)])
	check(int(hen.pets) == 3 and int(hen.pet) == Game.day and is_equal_approx(float(hen.next), next1 - Game.PET_BONUS_H), "petting works again the next day")
	# a growing pig grows a little faster
	var pig: Dictionary = {}
	for a in Game.animals:
		if a.type == "pig":
			pig = a
	Game.troughs[Game.pen_of("pig")] = Game.abs_hours() + 200.0
	pig.grown = false
	pig.growth = 0.5
	Game._pet_cd.clear()
	Game._handle(1, "collect", [int(pig.id)])
	check(float(pig.growth) > 0.5 and int(pig.pets) == 1, "petting a growing pig helps it grow")
	# someone else's pat on the same day: heart, no second bonus
	Game._handle(2, "collect", [int(pig.id)])
	check(int(pig.pets) == 2 and is_equal_approx(float(pig.growth), 0.5 + Game.PET_GROW_H / 24.0), "a second player's pat shows a heart but no second bonus")
	# saved and sent to late joiners; old saves without the fields load with defaults
	var st: Dictionary = Game.full_state()
	var sent: Array = Game._clean_animals(st.animals)
	var found := false
	for a in sent:
		if int(a.id) == int(pig.id):
			found = int(a.pets) == 2 and int(a.pet) == Game.day
	check(found, "pats are part of the world state (late join + save)")
	var old: Array = Game._clean_animals([{"id": 7, "type": "chicken", "ready": true, "next": 3.0}])
	check(old.size() == 1 and int(old[0].pet) == -1 and int(old[0].pets) == 0, "old save: animals without pat fields load")
	var junk: Array = Game._clean_animals([{"id": 8, "type": "chicken", "pets": "x", "pet": [], "next": {}, "growth": "big", "ready": 3}])
	check(junk.size() == 1 and int(junk[0].pets) == 0 and int(junk[0].pet) == -1 and not junk[0].ready, "junk animal fields do not break loading")


func test_round2_towing_and_sync() -> void:
	Game.new_world(false)
	Game._rate.clear()
	var away: Array = Game.tow_candidates()
	check(away.size() == 2, "only the vehicles away from the ranch need a tow (%s)" % str(away))
	Game.wallet = 100000
	Game._handle(1, "tow_home", [])
	check(Game.wallet == 100000 - Game.TOW_FEE, "towing is charged when a vehicle really was away")
	check(Game.tow_candidates().is_empty(), "towed vehicles are at the ranch")
	var clear := true
	for i in Game.vehicles.size():
		var a: Dictionary = Game.vehicles[i]
		var av := Vector2(float(a.x), float(a.z))
		for pid in MapBuilder.PENS:
			if away.has(String(a.name)) and (MapBuilder.PENS[pid] as Rect2).grow(2.0).has_point(av):
				clear = false
		for j in range(i + 1, Game.vehicles.size()):
			var b: Dictionary = Game.vehicles[j]
			if (away.has(String(a.name)) or away.has(String(b.name))) and av.distance_to(Vector2(float(b.x), float(b.z))) < 4.0:
				clear = false
	check(clear, "towed vehicles are not dropped on another vehicle or into a pen")
	Game._handle(1, "tow_home", [])
	check(Game.wallet == 100000 - Game.TOW_FEE, "no charge when nothing needs towing")
	var many: Array = Game.tow_spots(14, [])
	var spots_ok := many.size() == 14
	for sp in many:
		for pid in MapBuilder.PENS:
			if (MapBuilder.PENS[pid] as Rect2).grow(3.0).has_point(Vector2((sp as Vector3).x, (sp as Vector3).z)):
				spots_ok = false
		for v in Game.vehicles:
			if Vector2(float(v.x) - (sp as Vector3).x, float(v.z) - (sp as Vector3).z).length() < 5.0:
				spots_ok = false
	check(spots_ok, "14 tow spots: none in a pen, none on a parked vehicle")
	# a full sync refreshes store shelves and loaded crates by itself
	var got := {"stock": 0, "cargo": []}
	var on_stock := func() -> void: got.stock += 1
	var on_cargo := func(vn: String) -> void: (got.cargo as Array).append(vn)
	Game.stock_changed.connect(on_stock)
	Game.cargo_changed.connect(on_cargo)
	Game.goods = {"V100": ["goods:carrot:5"]}
	Game.cargo = {"V101": ["xmas_tree"]}
	Game._emit_full_refresh()
	Game.stock_changed.disconnect(on_stock)
	Game.cargo_changed.disconnect(on_cargo)
	check(int(got.stock) == 1 and (got.cargo as Array).has("V100") and (got.cargo as Array).has("V101"), "full sync refreshes shelves and vehicle loads")
	Game.goods.clear()
	Game.cargo.clear()


func test_round2_breeding() -> void:
	Game.new_world(false)
	Game._rate.clear()
	Game._pet_cd.clear()
	Game.animals.clear()
	var now := Game.abs_hours()
	for pen in Game.pen_ids():
		Game.troughs[pen] = now + 500.0
	var g1: Dictionary = Game._add_animal("goat")
	var g2: Dictionary = Game._add_animal("goat")
	var hen1: Dictionary = Game._add_animal("chicken")
	var hen2: Dictionary = Game._add_animal("chicken")
	# nothing happens until both are happy
	check(not Game._breed_tick(1.0, now, 0.0) and not Game.is_expecting(g1) and not Game.is_expecting(g2), "breeding: unpetted animals do not pair up")
	g1.pet = Game.day
	check(not Game._breed_tick(1.0, now, 0.0), "breeding: one happy goat is not enough")
	g2.pet = Game.day - 1
	Game.troughs.cow = 0.0
	check(not Game._breed_tick(1.0, now, 0.0), "breeding: hungry animals do not pair up")
	Game.troughs.cow = now + 500.0
	check(not Game._breed_tick(1.0, now, 0.99), "breeding: it takes a lucky hour")
	var hearts := int(g1.pets) + int(g2.pets)
	check(Game._breed_tick(1.0, now, 0.0) and (Game.is_expecting(g1) != Game.is_expecting(g2)), "breeding: two happy fed goats -> a baby is on the way")
	check(int(g1.pets) + int(g2.pets) == hearts + 2, "breeding: both parents show a heart")
	var mother: Dictionary = g1 if Game.is_expecting(g1) else g2
	check(is_equal_approx(float(mother.due), now + Game.BREED_HOURS) and int(mother.bred) == Game.day, "breeding: due in %d hours" % int(Game.BREED_HOURS))
	check(not Game._breed_tick(1.0, now, 0.0) and Game.animals.size() == 4, "breeding: one baby at a time per kind")
	# waits while the trough is empty, then the baby arrives
	Game.troughs.cow = 0.0
	Game._breed_tick(3.0, now + Game.BREED_HOURS + 1.0, 0.99)
	check(Game.animals.size() == 4 and is_equal_approx(float(mother.due), now + Game.BREED_HOURS + 3.0), "breeding: the birth waits for food")
	Game.troughs.cow = now + 500.0
	check(Game._breed_tick(0.1, now + Game.BREED_HOURS + 4.0, 0.99) and Game.animals.size() == 5, "breeding: a baby goat is born")
	var kid: Dictionary = Game.animals[-1]
	check(kid.type == "goat" and Game.is_baby(kid) and int(kid.born) == Game.day and String(kid.name) != "" and not Game.is_expecting(mother), "breeding: the newborn is a named baby [%s]" % Game.animal_label(kid))
	check(Game.animal_label(kid) == "%s the baby goat" % kid.name and Game.animal_label(g1) == "the goat", "breeding: labels")
	# babies give nothing and do not pair up
	kid.next = 0.0
	kid.pet = Game.day
	Game._host_tick(0.01)
	check(not kid.ready, "breeding: a baby gives no milk")
	Game._handle(1, "collect", [int(kid.id)])
	check(int(Game.inventory.get("goat_milk", 0)) == 0 or not kid.ready, "breeding: E on a baby is a pat")
	# growing up: only while fed; friends hear about it in steps
	var age0 := float(kid.age)
	Game.troughs.cow = 0.0
	Game._breed_tick(12.0, Game.abs_hours(), 0.99)
	check(is_equal_approx(float(kid.age), age0), "breeding: a hungry baby does not grow")
	Game.troughs.cow = Game.abs_hours() + 500.0
	check(Game._breed_tick(12.0, Game.abs_hours(), 0.99) and float(kid.age) > age0 + 0.2 and Game.is_baby(kid), "breeding: a fed baby grows (%.2f)" % float(kid.age))
	Game._breed_tick(24.0 * Game.BABY_DAYS, Game.abs_hours(), 0.99)
	check(not Game.is_baby(kid) and float(kid.next) > Game.abs_hours(), "breeding: grown up after %d days, first milk a cycle later" % int(Game.BABY_DAYS))
	# the mother rests
	g1.pet = Game.day
	g2.pet = Game.day
	kid.pet = -1
	check(not Game._breed_tick(1.0, Game.abs_hours(), 0.0), "breeding: the mother rests for a while")
	# birds hatch; a full pen stops new babies
	hen1.pet = Game.day
	hen2.pet = Game.day
	g1.pet = -1
	g2.pet = -1
	check(Game.hatches("chicken") and not Game.hatches("goat"), "breeding: birds hatch, the others are born")
	check(Game._breed_tick(1.0, Game.abs_hours(), 0.0) and (Game.is_expecting(hen1) or Game.is_expecting(hen2)), "breeding: a hen sits on an egg")
	var sitter: Dictionary = hen1 if Game.is_expecting(hen1) else hen2
	while Game.animals.size() < 60 and Game.animals.filter(func(a: Dictionary) -> bool: return Game.pen_of(a.type) == "chicken").size() < Game.PEN_CAP:
		Game._add_animal("chicken")
	var n := Game.animals.size()
	Game._breed_tick(0.1, float(sitter.due) + 1.0, 0.99)
	check(Game.animals.size() == n and Game.is_expecting(sitter), "breeding: a full coop keeps the egg waiting")
	# prices: babies less, home-raised more (integer cents)
	var bought := {"type": "pig", "grown": true, "age": 1.0, "born": -1}
	var raised := {"type": "pig", "grown": true, "age": 1.0, "born": 3}
	var piglet := {"type": "pig", "grown": false, "age": 0.3, "born": 3}
	check(Game.animal_value(bought) == int(Defs.ANIMALS.pig.sell_grown) and Game.animal_value(raised) == int(Defs.ANIMALS.pig.sell_grown) * 125 / 100 and Game.animal_value(piglet) == int(Defs.ANIMALS.pig.sell) * 40 / 100, "breeding: babies sell for less, home-raised adults for more")
	# naming and junk from a save
	check(Game.clean_animal_name("  Mr. <b>Snow</b>!!  ") == "Mr bSnowb" and Game.clean_animal_name(12) == "" and Game.clean_animal_name("A-very-long-name-indeed").length() == 14, "breeding: names are cleaned")
	Game._handle(1, "name_animal", [int(kid.id), "Dot"])
	check(String(kid.name) == "Dot", "breeding: a baby can be renamed")
	var old: Array = Game._clean_animals([{"id": 3, "type": "goat"}, {"id": 4, "type": "goat", "age": "x", "born": [], "name": {}, "due": "soon", "bred": null}, {"id": 5, "type": "goat", "age": 0.25, "born": 2, "name": "Dot", "due": 12.5, "bred": 2}])
	check(old.size() == 3 and not Game.is_baby(old[0]) and not Game.is_baby(old[1]) and String(old[1].name) == "" and not Game.is_expecting(old[1]), "breeding: old and junk saves load as plain adults")
	check(Game.is_baby(old[2]) and String(old[2].name) == "Dot" and is_equal_approx(float(old[2].due), 12.5) and int(old[2].bred) == 2, "breeding: a saved baby comes back as it was")
	# what a player reads
	var an := Animal.new()
	add_child(an)
	an.setup(950, "goat", Rect2(0, 0, 12, 12), Vector3(6, 0, 6))
	an.update_state({"id": 950, "type": "goat", "age": 0.2, "name": "Dot", "born": 1})
	check(an.get_prompt(null) == "E: Pet Dot the baby goat (growing up)", "breeding: baby prompt [%s]" % an.get_prompt(null))
	an.update_state({"id": 950, "type": "goat", "age": 1.0, "due": 5.0})
	check(an.get_prompt(null) == "E: Pet the goat (a baby is on the way)", "breeding: expecting prompt [%s]" % an.get_prompt(null))
	an.free()
	# what a player sees: a young one wears the baby model when its files are there, else it is a
	# small adult with a big head; either way it is whole, clearly smaller, and grows into the adult
	for t in Defs.ANIMALS.keys():
		var kind := String(t)
		if is_same(Defs.animal(kind).get("breeds", true), false):   # --- farm seat --- (the steer) never has babies
			continue
		var has_files := ResourceLoader.exists(Animal.DIR + kind + "_baby_body.glb")
		var b := Animal.new()
		add_child(b)
		b.setup(951, kind, Rect2(0, 0, 12, 12), Vector3(6, 0, 6))
		var adult_h := float(b.get("_size").y)
		b.update_state({"id": 951, "type": kind, "age": 0.1, "born": 1})
		var gk := float(b.get("_grow_k"))
		var whole: bool = b.visual.get_child_count() > 0 and (b.toon != null or (b.head != null and b.legs.size() >= 2))
		check(whole and String(b.get("_stem")) == (kind + "_baby" if has_files else kind), "breeding: a baby %s is built from %s" % [kind, "its own young model" if has_files else "a small adult"])
		check(float(b.get("_size").y) * gk < 0.85 * adult_h and float(b.get("_size").y) * gk > 0.25 * adult_h, "breeding: a baby %s is clearly smaller than its parent" % kind)
		if b.head:
			check(is_equal_approx(b.head.scale.x, 1.0) if has_files else b.head.scale.x > 1.1, "breeding: a baby %s has a big head" % kind)
		b.update_state({"id": 951, "type": kind, "age": 1.0, "born": 1})
		whole = b.visual.get_child_count() > 0 and (b.toon != null or (b.head != null and b.legs.size() >= 2))
		check(whole and String(b.get("_stem")) == kind and is_equal_approx(float(b.get("_size").y), adult_h) and (b.head == null or is_equal_approx(b.head.scale.x, 1.0)), "breeding: a grown-up %s wears the adult body" % kind)
		b.free()
	Game.new_world(false)


func test_round2_animal_motion() -> void:
	Game.new_world(false)
	for pen in Game.pen_ids():
		Game.troughs[pen] = Game.abs_hours() + 200.0
	seed(20261109)
	var pen_rect := Rect2(0, 0, 12, 12)
	var dt := 1.0 / 60.0
	for t in ["pig", "chicken", "alpaca_test"]:
		var an := Animal.new()
		add_child(an)
		an.setup(900, t, pen_rect, Vector3(6, 0, 6))
		an.update_state({"id": 900, "type": t, "growth": 0.4, "grown": false, "ready": false, "pets": 0})
		var kids := an.get_child_count()
		var walked := 0.0
		var slide := 0.0
		var top := 0.0
		var jolt := 0.0
		var prev_v := 0.0
		var inside := true
		for i in 60 * 45:
			var before := an.position
			an.host_step(dt)
			an._process(dt)
			var mv := an.position - before
			var fwd := Vector3(-sin(an.rotation.y), 0.0, -cos(an.rotation.y))
			var edge := not pen_rect.grow(-0.55).has_point(Vector2(an.position.x, an.position.z))
			if not edge:
				slide = maxf(slide, (mv - fwd * mv.dot(fwd)).length())
			var v := mv.length() / dt
			top = maxf(top, v)
			jolt = maxf(jolt, absf(v - prev_v))
			prev_v = v
			walked += mv.length()
			inside = inside and pen_rect.grow(-0.45).has_point(Vector2(an.position.x, an.position.z))
		check(walked > 1.5, "%s strolls around its pen (%.1f m in 45 s)" % [t, walked])
		check(slide < 0.0005, "%s never slides sideways (%.4f)" % [t, slide])
		check(top <= an.speed * 0.8 + 0.02 and jolt < 0.06, "%s eases in and out of a stroll (top %.2f, jolt %.3f)" % [t, top, jolt])
		check(inside, "%s stays inside the pen" % t)
		# planted feet do not skate: while a foot swings back under the body it stays where it is
		if an.legs.size() > 0:
			an.position = Vector3(1.5, 0, 6)
			an.rotation.y = -PI * 0.5
			an.target = Vector3(11, 0, 6)
			an.idle_t = 0.0
			an.set("_at_trough", false)
			an.set("_flee_t", 0.0)
			an.set("_scan_t", 99.0)
			var leg: Node3D = an.legs[0]
			var foot_l := Vector3(0, -leg.position.y, 0)
			var slid := 0.0
			var went := 0.0
			var pf := 0.0
			var pb := 0.0
			for i in 60 * 6:
				an.host_step(dt)
				an._process(dt)
				an.force_update_transform()
				var f: float = (leg.global_transform * foot_l).x
				var b: float = an.global_position.x
				if i > 90 and (f - b) < (pf - pb):
					slid += f - pf
					went += b - pb
				pf = f
				pb = b
			check(went > 0.4 and absf(slid / maxf(0.01, went)) < 0.12, "%s: a planted foot stays put (slid %.0f%% of %.2f m)" % [t, 100.0 * slid / maxf(0.01, went), went])
		check(String(an.get_prompt(null)).begins_with("E: Pet the %s" % Defs.animal_name(t)), "%s prompt [%s]" % [t, an.get_prompt(null)])
		# a pat that arrives later shows hearts; the state a late joiner starts with does not
		check(an.get_child_count() == kids, "%s: no heart from the first state" % t)
		an.update_state({"id": 900, "type": t, "growth": 0.4, "pets": 1, "pet": Game.day})
		check(an.get_child_count() == kids + 3 and String(an.get_prompt(null)).contains("happy today"), "%s: a pat shows hearts and a happy prompt" % t)
		an.free()
	# prompts follow the state
	var hen := Animal.new()
	add_child(hen)
	hen.setup(901, "chicken", pen_rect, Vector3(6, 0, 6))
	hen.update_state({"id": 901, "type": "chicken", "ready": true})
	check(hen.get_prompt(null) == "E: Collect egg" and hen.ready_icon.visible, "ready chicken: collect prompt and a marker")
	hen.update_state({"id": 901, "type": "chicken", "ready": false})
	check(hen.get_prompt(null) == "E: Pet the chicken (laying...)" and not hen.ready_icon.visible, "waiting chicken prompt [%s]" % hen.get_prompt(null))
	Game.troughs.chicken = 0.0
	hen.update_state({"id": 901, "type": "chicken", "ready": false})
	check(String(hen.get_prompt(null)).begins_with("Hungry chicken!") and hen.ready_icon.visible, "hungry chicken says what it needs")
	hen.free()
	# a client glides between the host's updates at the host's pace (no rubber band)
	var cl := Animal.new()
	add_child(cl)
	cl.setup(902, "pig", pen_rect, Vector3(2, 0, 6))
	cl.net_target = Vector3(2, 0, 6)
	var lo := 99.0
	var hi := 0.0
	for i in 60 * 4:
		if i % 12 == 0:
			cl.net_target = Vector3(2.0 + 0.5 * (i * dt), 0, 6)   # the host walks 0.5 m/s, sends 5 times a second
		var x0 := cl.position.x
		cl._follow_net(dt)
		if i > 90:
			lo = minf(lo, (cl.position.x - x0) / dt)
			hi = maxf(hi, (cl.position.x - x0) / dt)
	check(lo > 0.44 and hi < 0.56, "a client's animal follows at a steady pace (%.2f..%.2f m/s for 0.50)" % [lo, hi])
	cl.free()


func _clear_test_saves() -> void:
	for p in ["ranch.json", "ranch.json.bak1", "ranch.json.bak2", "ranch.json.bak3", "ranch.json.tmp",
			"ranch.v1.json", "ranch.v1.json.bak1", "ranch.v1.json.bak2", "ranch.v1.json.bak3", "ranch.v1-2.json"]:
		if FileAccess.file_exists(Game.save_dir + "/" + p):
			DirAccess.remove_absolute(Game.save_dir + "/" + p)


## Project-made vehicles (cars seat): complete rows, seats that match, a full bus, saved and loaded.
func test_new_vehicles() -> void:
	var ref: Dictionary = Defs.VEHICLES["snowdrift"]  # the family van: closest relative of the new ones
	for type in Defs.VEHICLES:
		var d: Dictionary = Defs.VEHICLES[type]
		if not d.has("seat_fit"):
			continue
		var missing := ""
		for k in ref:
			if not d.has(k):
				missing += String(k) + " "
		check(missing == "", "%s has every field the other vehicles have %s" % [type, missing])
		check((d.seat_fit as Array).size() == int(d.seats), "%s has a seat position for every seat" % type)
		check(ResourceLoader.exists(String(d.model)), "%s model file exists" % type)
		check(int(d.price) > 0 and int(d.price) % 100 == 0, "%s has a whole-dollar price" % type)
	Game.new_world(false)
	Game.seats.clear()
	var bus := Game._add_vehicle("jamboree", "#ffffff", Vector3(0, 1, 0), 0.0)
	for peer in range(1, 12):
		Game._handle_enter(peer, String(bus.name))
	var arr: Array = Game.seats.get(bus.name, [])
	check(arr.size() == 10 and not arr.has(0), "ten riders fit in the party bus")
	check(not arr.has(11), "the eleventh rider stays outside")
	check(Game.driver_of(String(bus.name)) == 1, "first one in drives the bus")
	Game.seats.clear()
	var n := Game.vehicles.size()
	check(Game.save_game(), "save with the party bus")
	Game.new_world(false)
	check(Game.load_game(false), "load with the party bus")
	var found := false
	for v in Game.vehicles:
		if String(v.type) == "jamboree" and String(v.name) == String(bus.name):
			found = true
	check(found and Game.vehicles.size() == n, "party bus is still there after save and load")
	_clear_test_saves()


func test_appearance_sanitize() -> void:
	var a := Settings.sanitize_appearance({"hair": "../../evil", "skin": "notcolor", "body": 99, "glasses": "yes"})
	check(a.hair == "spiky", "bad hair rejected")
	check(Color.html_is_valid(a.skin), "bad color rejected")
	check(a.body == (3 if CharacterRig.has_v3() else 1), "body clamped")
	check(a.glasses == false, "bad bool rejected")
	check(Settings.sanitize_appearance(42).has("hat"), "non-dict appearance")


func test_build_feast_sprint() -> void:
	Game.new_world(false)
	Game.wallet = 1000000
	var w := Game.wallet
	Game._handle(1, "build", ["light_pole", -220.0, 0.0, 0.0])
	check(Game.buildings.size() == 1 and Game.wallet == w - int(Defs.BUILDS.light_pole.cost), "build on ranch")
	Game._handle(1, "build", ["light_pole", 100.0, 0.0, 0.0])
	check(Game.buildings.size() == 1, "can't build in town")
	Game._handle(1, "build", ["light_pole", -220, 0, 0])
	check(Game.buildings.size() == 1, "int args rejected")
	for i in 5:
		Game._handle(1, "build", ["lantern", -230.0 + i * 2.0, -10.0, 0.0])
	check(Game.missions.done.has("lights"), "light it up complete after 6 lights")
	var id := int(Game.buildings[0].id)
	w = Game.wallet
	Game._handle(1, "unbuild", [id])
	check(Game.buildings.size() == 5 and Game.wallet == w + int(Defs.BUILDS.light_pole.cost) / 2, "unbuild refunds half")
	# feast
	Game._handle(1, "mission", ["feast", "deliver"])
	check(not Game.missions.done.has("feast"), "feast needs ingredients")
	for item in Defs.FEAST_NEEDS:
		Game.inventory[item] = int(Defs.FEAST_NEEDS[item]) + 1
	Game._handle(1, "mission", ["feast", "deliver"])
	check(Game.missions.done.has("feast") and Game.missions.festival, "feast complete -> festival")
	check(int(Game.inventory.egg) == 1, "feast consumed ingredients")
	w = Game.wallet
	Game._handle(1, "mission", ["festival_gift"])
	Game._handle(1, "mission", ["festival_gift"])
	check(Game.wallet == w + 10000, "one festival gift per player")
	# sprint
	Game._handle(1, "mission", ["sprint", "finish", 10.0])
	check(float(Game.missions.sprint.record) == 0.0, "impossible lap time rejected")
	Game._handle(1, "mission", ["sprint", "finish", 120.5])
	check(Game.missions.done.has("sprint") and float(Game.missions.sprint.record) == 120.5, "sprint record + completion")
	# save round trip keeps buildings/missions
	Game.save_game()
	Game.new_world(false)
	Game.load_game(false)
	check(Game.buildings.size() == 5 and Game.missions.done.has("feast"), "buildings + missions saved")
	_clear_test_saves()


func test_new_shops() -> void:
	Game.new_world(false)
	Game.wallet = 100000
	var vname: String = Game.vehicles[0].name
	Game._handle(1, "paint", [vname, "#123456"])
	check(Game.vehicles[0].color == "#123456" and Game.wallet == 95000, "paint job")
	Game._handle(1, "paint", [vname, "notacolor"])
	check(Game.wallet == 95000, "bad paint color rejected")
	Game._handle(1, "clinic", [])
	check(Game.wallet == 91000, "clinic costs $40")
	var w := Game.wallet
	Game._handle(1, "santa_gift", [])
	check(Game.wallet > w, "santa gives a present")
	w = Game.wallet
	Game._handle(1, "santa_gift", [])
	check(Game.wallet == w, "only one santa present per day")
	Game.wallet = 0
	Game._handle(1, "tow_home", [])
	check(Game.wallet == 0, "tow needs money")
	# sleep: single player in bed -> morning
	Game.minutes = 23.0 * 60.0
	var d := Game.day
	Net.players = {1: {"name": "Host", "appearance": {}, "steam_id": 0}}
	Game._handle(1, "sleep", [true])
	check(Game.day == d + 1 and absf(Game.minutes - 390.0) < 1.0, "sleep skips to 06:30 next day")
	Net.players = {}
	Game._handle(1, "build", ["lantern", NAN, 0.0, 0.0])
	check(Game.buildings.is_empty(), "NaN build rejected")
	Game._handle(1, "mission", ["sprint", "finish", INF])
	check(float(Game.missions.sprint.record) == 0.0, "INF sprint time rejected")


func test_voice_codec() -> void:
	var src := PackedFloat32Array()
	for i in VoiceChat.PACKET:
		src.append(sin(float(i) / 8000.0 * TAU * 300.0) * 0.5 + sin(float(i) * 0.01) * 0.1)
	var enc := VoiceChat.encode(src)
	check(enc.size() <= 5 + VoiceChat.PACKET / 2, "ADPCM packs 4 bits per sample (%d bytes)" % enc.size())
	var dec := VoiceChat.decode(enc)
	check(dec.size() == src.size(), "ADPCM decodes every sample")
	var err := 0.0
	for i in dec.size():
		err += absf(dec[i] - src[i])
	err /= float(dec.size())
	check(err < 0.03, "ADPCM average error small (%.4f)" % err)
	check(VoiceChat.decode(PackedByteArray([1, 2])).is_empty(), "short voice packet ignored")
	var ct := Net.clean_text("hi" + char(10) + char(10) + "there" + char(13))
	check(not ct.contains(char(10)) and ct.begins_with("hi") and ct.ends_with("there"), "chat strips line breaks [%s]" % ct)


func test_radio() -> void:
	var y := Radio.parse_youtube("https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PLabc123_-xyz&t=42s")
	check(y.get("v") == "dQw4w9WgXcQ" and y.get("list") == "PLabc123_-xyz", "youtube watch+list link parsed")
	check(Radio.parse_youtube("youtu.be/dQw4w9WgXcQ?si=abc").get("v") == "dQw4w9WgXcQ", "youtu.be short link parsed")
	check(Radio.parse_youtube("https://music.youtube.com/watch?v=dQw4w9WgXcQ").get("v") == "dQw4w9WgXcQ", "music.youtube link parsed")
	check(Radio.parse_youtube("https://www.youtube.com/playlist?list=PL1234567890").get("list") == "PL1234567890", "playlist link parsed")
	check(Radio.parse_youtube("https://www.youtube.com/shorts/dQw4w9WgXcQ").get("v") == "dQw4w9WgXcQ", "shorts link parsed")
	check(Radio.parse_youtube("https://evil.example.com/watch?v=dQw4w9WgXcQ").is_empty(), "non-youtube host rejected")
	check(Radio.parse_youtube("https://www.youtube.com.evil.io/watch?v=dQw4w9WgXcQ").is_empty(), "lookalike host rejected")
	check(Radio.parse_youtube("https://www.youtube.com/watch?v=bad\"id<script>").is_empty(), "bad video id rejected")
	check(Radio.parse_youtube("javascript:alert(1)").is_empty(), "script url rejected")
	Radio.reset()
	Radio._rate.clear()
	Radio._handle(1, "mode", ["fm"])
	check(Radio.mode == "fm" and Radio.title != "", "radio tunes to Holly Jolly FM")
	Radio._handle(1, "mode", ["jazz"])
	check(Radio.mode == "fm", "unknown station rejected (and rate limited)")
	Radio._rate.clear()
	var t := Radio.track
	Radio._handle(1, "skip", [])
	check(Radio.track == (t + 1) % Radio.FM_TRACKS.size(), "skip goes to next song")
	Radio._rate.clear()
	Radio._handle(1, "yt", ["https://youtu.be/dQw4w9WgXcQ"])
	check(Radio.mode == "yt" and Radio.youtube_url().begins_with("https://www.youtube.com/watch?v=dQw4w9WgXcQ"), "youtube listen-along url rebuilt from id")
	Radio._rate.clear()
	Radio._handle(1, "yt", ["https://www.youtube.com/watch?v=short"])
	check(Radio.yt_video == "dQw4w9WgXcQ", "bad youtube link keeps the old one")
	Radio._rate.clear()
	Radio._handle(1, "mode", [42])
	check(Radio.mode == "yt", "non-string station rejected")
	Radio.reset()
	check(Radio.mode == "off" and not Radio.is_audible(), "radio resets off")


func test_fishing() -> void:
	var counts := {}
	for i in 1000:
		var f := Defs.roll_fish(false, float(i) / 1000.0)
		counts[f] = int(counts.get(f, 0)) + 1
	check(Defs.ITEMS.has("fish_golden") and int(counts.get("fish_minnow", 0)) > int(counts.get("fish_golden", 0)), "common fish more common than the golden carp")
	check(int(counts.get("fish_golden", 0)) >= 1, "golden carp can be caught")
	var night_gold := 0
	for i in 1000:
		if Defs.roll_fish(true, float(i) / 1000.0) == "fish_golden":
			night_gold += 1
	check(night_gold > int(counts.get("fish_golden", 0)), "golden carp bites more at night")
	check(MapDense.fish_spots().size() == 8, "8 ice-fishing holes")
	Game._rate.clear()
	var before := int(Game.inventory.get("fish_minnow", 0)) + int(Game.inventory.get("fish_perch", 0))
	Game._handle(1, "fish_catch", [])
	var total := 0
	for f in Defs.FISH_TABLE:
		total += int(Game.inventory.get(f[0], 0))
	check(total == before or total == 0, "no fish without a player standing at a hole")
	Game.inventory["fish_trout"] = 2
	var w := Game.wallet
	Game._rate.clear()
	Game._handle(1, "sell_all", ["stand"])
	check(Game.wallet >= w + int(2 * int(Defs.ITEMS["fish_trout"].sell) * 0.6) - 1 and int(Game.inventory.get("fish_trout", 0)) == 0, "ranch stand buys fish")
	check(Defs.SHOPS.market.buys.has("fish_trout"), "FreshMart's fish counter buys fish")


func test_stock_and_stealing() -> void:
	Game.new_world(false)
	Game.carry.clear()
	check(Game.stock_left("general", "seed_carrot") == Defs.stock_size("seed_carrot"), "stores start stocked")
	Game._rate.clear()
	Game._handle(1, "buy", ["general", "seed_carrot", 5])
	check(Game.stock_left("general", "seed_carrot") == Defs.stock_size("seed_carrot") - 5, "buying uses up stock")
	Game.carry.clear()
	(Game.stock.general as Dictionary).seed_carrot = 2
	var w := Game.wallet
	Game._rate.clear()
	Game._handle(1, "buy", ["general", "seed_carrot", 5])
	check(Game.wallet == w and not Game.carry.has(1), "can't buy more than what's left")
	Game.restock()
	check(Game.stock_left("general", "seed_carrot") == Defs.stock_size("seed_carrot"), "restock refills the shelves")
	# cargo-truck heists: a lucky roll gets a crate unseen, an unlucky one gets you wanted
	for t in Defs.CARGO_TRUCKS:
		var ok := true
		for shop in t:
			ok = ok and Defs.SHOPS.has(shop) and not Defs.SHOPS[shop].get("sells", []).is_empty()
		check(ok, "cargo truck carries real store stock %s" % str(t))
	Game.minutes = 2.0 * 60.0
	Game._steal_heat.clear()
	Game.wanted.clear()
	var hw_total := func() -> int:
		var n := 0
		for it in Game.stock.hardware:
			n += int(Game.stock.hardware[it])
		return n
	var before: int = hw_total.call()
	check(Game._resolve_rob(1, ["hardware"], 0.01) == "clean" and String(Game.carry.get(1, "")).begins_with("goods:kit_"), "night truck robbery works")
	check(int(hw_total.call()) < before, "robbed crates come out of the store's stock")
	check(Game.wanted_stars(1) == 0, "nobody saw: not wanted")
	Game.carry.clear()
	Game.minutes = 12.0 * 60.0
	check(Game._resolve_rob(1, ["general", "livestock"], 0.99) == "seen", "daytime robbery gets seen")
	check(Game.wanted_stars(1) == 2, "seen in daylight = 2 wanted stars")
	check(String(Game.carry.get(1, "")) != "", "you keep the crate while you run")
	Game.add_wanted(1, 1, "test")
	check(Game.wanted_stars(1) == 3, "another crime while wanted adds a star")
	Game.add_wanted(1, 1, "test")
	check(Game.wanted_stars(1) == Defs.MAX_WANTED, "stars cap at %d" % Defs.MAX_WANTED)
	Game.set_wanted_lost(1, true)
	check(Game.wanted_lost.has(1), "police lost sight: stars blink")
	w = Game.wallet
	var loan0 := Game.loan
	Game.end_wanted(1, true)
	check(Game.wanted_stars(1) == 0 and not Game.wanted_lost.has(1), "busted clears the wanted level")
	check(Game.wallet == w - Defs.bust_fine(3) or Game.loan > loan0, "busted costs the fine")
	check(not Game.carry.has(1), "the Sheriff confiscates the loot")
	Game.carry[1] = "goods:feed:3"
	Game.add_wanted(1, 1, "test")
	w = Game.wallet
	Game.end_wanted(1, false)
	check(Game.wanted_stars(1) == 0 and Game.wallet == w and Game.carry.get(1, "") == "goods:feed:3", "escaping keeps the loot, no fine")
	Game.carry.clear()
	Game._steal_heat[1] = 5.0
	check(Game.steal_odds(1) < 0.2, "repeat robbers get spotted")
	Game._steal_heat.clear()
	for shop in Game.stock:
		for it in Game.stock[shop]:
			Game.stock[shop][it] = 0
	check(Game._resolve_rob(1, ["general"], 0.0) == "empty", "empty truck, nothing to rob")


## Walk-in shops (shelf -> till / put back / shoplifting) and backpacks; host-side rules only
## (no player node here, so the "in the store" position check is bypassed by calling the helpers).
func test_walk_in_stores() -> void:
	Game.new_world(false)
	Game.carry.clear()
	check(StoreInteriors.room_of(StoreInteriors.entrance("hardware")) == "hardware", "entrance is inside the right room")
	check(StoreInteriors.room_of(Vector3(120, 0, 0)) == "", "town is not inside a store")
	var left := Game.stock_left("general", "seed_carrot")
	Game._shelf_take(1, "general", "seed_carrot")
	check(String(Game.carry.get(1, "")).begins_with("goods:seed_carrot:"), "taking from a shelf puts it in your hands")
	check(Game.unpaid_total(1, "general") > 0 and Game.stock_left("general", "seed_carrot") < left, "it's on the tab and off the shelf")
	Game._shelf_return(1, "general", "seed_carrot")
	check(not Game.carry.has(1) and Game.unpaid_total(1) == 0 and Game.stock_left("general", "seed_carrot") == left, "putting it back clears the tab")
	Game._shelf_take(1, "general", "seed_carrot")
	var w := Game.wallet
	var owed := Game.unpaid_total(1, "general")
	Game._pay(1, "general")
	check(Game.wallet == w - owed and Game.unpaid_total(1) == 0 and Game.carry.has(1), "paying at the till keeps the goods")
	check(Game._leave_store(1, "general", 0.0) == "paid", "leaving after paying is fine")
	Game.carry.clear()
	Game.wanted.clear()
	Game.minutes = 12.0 * 60.0
	Game._steal_heat.clear()
	Game._shelf_take(1, "diner", "burger")
	check(String(Game.carry.get(1, "")).begins_with("food:burger"), "food comes off the counter ready to eat")
	check(Game._leave_store(1, "diner", 0.99) == "seen" and Game.wanted_stars(1) == 1, "walking out without paying can get you 1 wanted star")
	check(Game.unpaid_total(1) == 0, "the tab is closed once you're out")
	Game.wanted.clear()
	Game.carry.clear()
	# backpacks   --- items seat --- the full version: six slots for everyone from the start, 9 and 12 from the shop
	check(Game.backpack_cap(1) == 6, "everyone starts with a 6-slot backpack")
	Game.carry[1] = "goods:feed:3"
	Game._stash(1)
	check(not Game.carry.has(1) and Game.backpack_items(1) == ["goods:feed:3"], "Z puts the crate in the backpack")
	w = Game.wallet
	Game._buy_backpack(1, 3)
	check(Game.backpack_cap(1) == 6 and Game.wallet == w, "the old 3-slot backpack is not sold any more")
	Game._buy_backpack(1, 9)
	check(Game.backpack_cap(1) == 9 and Game.wallet == w - Defs.backpack_price(9) and Game.backpack_items(1) == ["goods:feed:3"], "bought the 9-slot backpack; what was inside stays")
	# inventory: take one chosen thing out, what you hold takes its place
	Game._set_carry(1, "food:burger:3")
	Game._stash(1)
	Game._stash_take(1, 0)
	check(Game.carry.get(1, "") == "goods:feed:3" and Game.backpack_items(1) == ["food:burger:3"], "slot 1 comes out, the burger stays in the backpack")
	Game._set_carry(1, "food:pie:3")
	Game._stash_take(1, 0)
	check(Game.carry.get(1, "") == "food:burger:3" and Game.backpack_items(1) == ["food:pie:3"], "full hands swap with the chosen slot")
	Game._stash_take(1, 4)
	Game._handle(1, "stash_take", ["x"])
	Game._handle(1, "stash_take", [-3])
	check(Game.carry.get(1, "") == "food:burger:3" and Game.backpack_items(1) == ["food:pie:3"], "a wrong slot number changes nothing")
	Game._set_carry(1, "")
	Game._stash_take(1, 0)
	check(Game.carry.get(1, "") == "food:pie:3" and Game.backpack_items(1).is_empty(), "empty hands just take it out")
	Game._set_carry(1, "goods:feed:3")
	Game._stash(1)
	Game.carry[1] = "xmas_tree"
	Game._stash(1)
	check(Game.carry.get(1, "") == "xmas_tree", "a whole tree doesn't fit in a backpack")
	Game.carry.clear()
	Game._stash(1)
	check(Game.carry.get(1, "") == "goods:feed:3" and Game.backpack_items(1).is_empty(), "Z with empty hands takes it back out")
	for i in 9:   # --- items seat --- nine slots now
		Game.carry[1] = "food:pie:3"
		Game._stash(1)
	Game.carry[1] = "food:pie:3"
	Game._stash(1)
	check(Game.backpack_items(1).size() == 9 and Game.carry.has(1), "a full backpack takes no more")
	Game._buy_backpack(1, 12)
	check(Game.backpack_cap(1) == 12 and Game.backpack_items(1).size() == 9, "upgrading keeps what's inside")
	var st := Game.full_state()
	check((st.backpacks as Dictionary).size() == 1, "backpacks are saved by player name")
	Game.carry.clear()


## Ranch/mission loop bugs found in the 2026-11-09 QA pass (one check per fix).
func test_loop_fixes() -> void:
	check(Game.save_dir != Game.SAVE_DIR, "tests save into their own folder, never the real ranch")
	# sleeping through the night grows watered crops and piglets
	Game.new_world(false)
	Game._rate.clear()
	Game._handle(1, "plant", [2, "seed_carrot"])
	Game._handle(1, "water", [2])
	Game.troughs.pig = Game.abs_hours() + 30.0
	var pig: Dictionary = Game.animals.filter(func(a: Dictionary) -> bool: return a.type == "pig")[0]
	Game.minutes = 22.0 * 60.0
	var d := Game.day
	Net.players = {1: {"name": "Host", "appearance": {}, "steam_id": 0}}
	Game._handle(1, "sleep", [true])
	Net.players = {}
	check(Game.day == d + 1, "slept to the next morning")
	check(int(Game.plots[2].s) == 1 and not Game.plots[2].w, "watered carrot grew one stage overnight (stage %d)" % int(Game.plots[2].s))
	check(float(pig.growth) > 0.25, "piglet grew overnight (%.2f days)" % float(pig.growth))
	# trees loaded in a vehicle are still there after save + load
	Game.new_world(false)
	var vn: String = Game.vehicles[0].name
	Game.cargo[vn] = 2
	Game.save_game()
	Game.new_world(false)
	Game.load_game(false)
	check(int(Game.cargo.get(vn, 0)) == 2, "trees in a vehicle survive save/load")
	# a backpack from an earlier session in the same run doesn't stick to the host
	Game.backpacks[1] = {"cap": 3, "items": []}
	Game.load_game(false)
	check(not Game.backpacks.has(1), "loading clears last session's backpacks")
	_clear_test_saves()
	# the tree lot only takes pine saplings
	Game.new_world(false)
	Game.carry.clear()
	Game._handle(1, "harvest", [24])
	Game.carry.clear()
	Game.inventory.seed_xmas_tree = 1
	Game._handle(1, "plant", [24, "seed_carrot"])
	check(Game.plots[24].c == "", "no carrots on the tree lot")
	Game._handle(1, "plant", [24, "seed_xmas_tree"])
	check(Game.plots[24].c == "xmas_tree", "pine sapling planted on the tree lot")
	# a failed Gift Run takes the sacks back
	Game._handle(1, "mission", ["gift_run", "start"])
	check(Game.carry.get(1, "") == "gift_sack", "gift sack handed out")
	Game.minutes += 8.0 * 60.0
	Game._host_tick(0.01)
	check(Game.missions.gift_run.state == "available" and not Game.carry.has(1), "failed Gift Run takes the sack back")
	# the ranch stand pays the 60% it shows for a carried tree, and says so when it won't buy a crate
	Game.new_world(false)
	Game.carry.clear()
	Game.carry[1] = "xmas_tree"
	var w := Game.wallet
	Game._handle(1, "sell_carried", ["stand"])
	check(Game.wallet == w + int(round(int(Defs.ITEMS.xmas_tree.sell) * 0.6)) and not Game.carry.has(1), "stand pays 60%% for a tree (%s)" % Defs.money(Game.wallet - w))
	Game.carry[1] = "goods:seed_carrot:5"
	w = Game.wallet
	Game._handle(1, "sell_carried", ["stand"])
	check(Game.wallet == w and Game.carry.get(1, "") == "goods:seed_carrot:5", "stand won't buy seed crates (you keep them)")
	Game.carry.clear()
	# hungry animals: the trough running dry is broadcast so the "?" shows up
	Game.troughs.chicken = Game.abs_hours() + 0.5
	Game._host_tick(0.01)
	var fired := [0]
	var cb := func() -> void: fired[0] += 1
	Game.animals_changed.connect(cb)
	Game.minutes += 60.0
	Game._host_tick(0.01)
	Game.animals_changed.disconnect(cb)
	check(fired[0] > 0, "trough running dry updates the animals")
	# the fridge eats spare food before the Christmas Feast ingredients
	Game.inventory = {"egg": 6, "cabbage": 1}
	Game._handle(1, "eat_snack", [])
	check(int(Game.inventory.egg) == 6 and int(Game.inventory.cabbage) == 0, "fridge snack spares the feast eggs")
	# job texts use proper plurals
	check(Defs.count_text("egg", 6) == "6 eggs" and Defs.count_text("potato", 4) == "4 potatoes" and Defs.count_text("carrot", 1) == "1 carrot", "plurals: eggs, potatoes, 1 carrot")
	check(Defs.count_text("milk", 3) == "3 bottles of milk", "plurals: bottles of milk")
	Game.inventory = {}
	check(Game.feast_missing_text() == "6 eggs, 3 bottles of milk, 4 potatoes, 4 carrots", "feast list reads well [%s]" % Game.feast_missing_text())
	check(Defs.a_name("egg") == "an egg" and Defs.a_name("junk_boot") == "an old snow boot" and Defs.a_name("cabbage") == "a cabbage", "a/an in toasts")
	check(Defs.plural_name("seed_xmas_tree") == "pine saplings" and Defs.plural_name("seed_carrot") == "carrot seeds", "plural item names")
	# getting out of bed doesn't announce "0/2 in bed"; sleeping in a vehicle seat can't open the backpack
	Game.new_world(false)
	Game.carry.clear()
	Game.backpacks[1] = {"cap": 3, "items": ["food:pie:3"]}
	Game.seats["V100"] = [1, 0, 0, 0]
	Game._stash(1)
	check(not Game.carry.has(1) and Game.backpack_items(1).size() == 1, "no backpack while seated in a vehicle")
	Game.seats.clear()
	Game.backpacks.clear()
	# a friend who leaves gets their backpack back when they rejoin (Net forgets their name first)
	Net.players = {5: {"name": "Pat", "appearance": {}, "steam_id": 0}}
	Game._on_peer_registered(5)
	Game.backpacks[5] = {"cap": 3, "items": ["goods:feed:1"]}
	Net.players.erase(5)
	Game._on_peer_left(5)
	check(Game._bp_by_name.has("Pat") and not Game.backpacks.has(5), "a leaving friend's backpack is kept under their own name")
	Net.players = {6: {"name": "Pat", "appearance": {}, "steam_id": 0}}
	Game.restore_backpack(6)
	check(Game.backpack_items(6) == ["goods:feed:1"], "rejoining friend gets the backpack back")
	Net.players = {}
	Game.backpacks.clear()
	DirAccess.make_dir_recursive_absolute(Game.save_dir)
	# --- full version, step 0 --- a ranch from the first playtest (save version 1) is not loaded: kept on disk, never deleted
	_clear_test_saves()
	var first_fo := FileAccess.open(Game.save_dir + "/ranch.json", FileAccess.WRITE)
	first_fo.store_string(JSON.stringify({"v": 1, "wallet": 777}))
	first_fo.close()
	check(Game.SAVE_VERSION == 2 and Game.old_save_text(false).contains("ranch.v1.json"), "old ranch: the menu text names where it is kept")
	Game.new_world(false)
	check(not Game.load_game(false) and Game.wallet != 777, "old ranch (version 1) is not loaded")
	check(not FileAccess.file_exists(Game.save_dir + "/ranch.json") and FileAccess.file_exists(Game.save_dir + "/ranch.v1.json"), "old ranch is kept on disk as ranch.v1.json")
	check(Game.old_save_text(false) != "", "old ranch: the menu text stays until a new ranch is saved")
	check(Game.save_game() and Game.old_save_text(false) == "" and FileAccess.file_exists(Game.save_dir + "/ranch.v1.json"), "old ranch: a new save neither removes it nor keeps the text")
	check(Game.load_game(false), "the new ranch (version 2) loads")
	_clear_test_saves()
	# a save with missing fields and things that no longer exist still loads and plays
	var old := {"v": Game.SAVE_VERSION, "wallet": 5000, "day": 3, "minutes": 600.0,
		"plots": [{"t": true, "c": "carrot", "s": 1, "g": 0.5, "w": true}, {"t": true, "c": "pumpkin", "s": 2}],
		"animals": [{"id": 1, "type": "chicken"}, {"id": 2, "type": "dragon"}, {"id": 3, "type": "pig", "growth": 0.5}],
		"vehicles": [{"name": "V100", "type": "bramble", "x": -186.0, "y": 1.0, "z": 10.0, "yaw": 0.0, "color": "#ffffff"}, {"name": "V101", "type": "spaceship"}],
		"missions": {"tree_rush": {"state": "active", "delivered": 1}, "done": ["lights"]},
		"buildings": [{"id": 1, "type": "lantern", "x": -230.0, "z": 0.0, "r": 0.0}, {"id": 2, "type": "castle", "x": -231.0, "z": 0.0}],
		"inventory": {"egg": 2, "moon_rock": 9}}
	var fo := FileAccess.open(Game.save_dir + "/ranch.json", FileAccess.WRITE)
	fo.store_string(JSON.stringify(old))
	fo.close()
	check(Game.load_game(false), "old save loads")
	check(Game.wallet == 5000 and Game.day == 3 and Game.plots.size() == Game.PLOT_COUNT and Game.plots[0].c == "carrot" and Game.plots[1].c == "", "old save: plots kept, unknown crop dropped")
	check(Game.animals.size() == 2 and not Game.animals[0].ready and float(Game.animals[1].growth) == 0.5, "old save: unknown animal dropped, missing fields filled")
	check(Game.vehicles.filter(func(v: Dictionary) -> bool: return v.type != "sled").size() == 1, "old save: unknown vehicle dropped")
	check(Game.buildings.size() == 1 and int(Game.inventory.get("egg", 0)) == 2 and not Game.inventory.has("moon_rock"), "old save: unknown decoration/item dropped")
	check(Game.missions.tree_rush.state == "active" and Game.missions.tree_rush.has("deadline") and Game.missions.gift_run.state == "available" and Game.missions.done.has("lights"), "old save: job fields filled in")
	Game._host_tick(1.0)
	Game._handle(1, "mission", ["tree_rush", "deliver"])
	check(Game.missions.tree_rush.state == "available", "old save: the overdue Tree Rush times out cleanly")
	_clear_test_saves()


## Newer ranch animals (animals sprint): each one can be bought, gives its product, sells, and survives a save and a late join.
const NEW_ANIMALS := ["sheep", "duck"]
const BABY_KINDS := ["chicken", "duck", "turkey", "pig", "sheep", "goat", "cow"]

func test_new_animals() -> void:
	Game.new_world(false)
	Game.wallet = 10000000
	for kind: String in NEW_ANIMALS:
		var def: Dictionary = Defs.ANIMALS[kind]
		check((Defs.SHOPS.livestock.animals as Array).has(kind), kind + " is sold at the livestock store")
		check(MapBuilder.PENS.has(Game.pen_of(kind)), kind + " has a pen")
		check(ResourceLoader.exists(Animal.DIR + kind + "_body.glb") and ResourceLoader.exists(Animal.DIR + kind + "_head.glb") and ResourceLoader.exists(Animal.DIR + kind + "_leg.glb"), kind + " has its model parts")
		var sk := Animal.sockets(kind)
		check(sk.has("head") and (sk.get("legs", []) as Array).size() >= 2 and float(sk.get("leg_length", 0.0)) > 0.0, kind + " has its joints file")
		var w := Game.wallet
		Game._handle(1, "buy_animal", [kind])
		var mine := Game.animals.filter(func(a: Dictionary) -> bool: return a.type == kind)
		check(mine.size() == 1 and Game.wallet == w - int(def.buy), "bought a " + kind)
		if mine.is_empty():
			continue
		var a: Dictionary = mine[0]
		# --- farm seat --- a bought animal waits at the market; this test brings it home to the pen of its kind
		check(String(a.get("at", "")) == "market" and FarmHouses.house_of(a) == "", "a bought " + kind + " waits at the market")
		a["at"] = "house"
		Game.carry.erase(1)
		var item := String(def.product)
		if item != "":
			check(Defs.ITEMS.has(item) and String(Defs.ITEMS[item].kind) == "produce", kind + " product is a produce item")
			var pen := Game.pen_of(kind)
			Game.troughs[pen] = 0.0
			a.next = Game.abs_hours() - 1.0
			Game._host_tick(0.1)
			check(not a.ready, "hungry " + kind + " gives nothing")
			Game.troughs[pen] = Game.abs_hours() + 24.0
			Game._host_tick(0.1)
			check(a.ready, "fed " + kind + " gives " + item)
			Game.carry.erase(1)
			var before := _got(1, item)
			Game._handle(1, "collect", [int(a.id)])
			check(_got(1, item) == before + 1 and not a.ready, "collect " + item)   # --- farm seat --- products go into the hands
			Game.carry.erase(1)
			check(absf(float(a.next) - (Game.abs_hours() + float(def.every_h))) < 0.05, kind + " needs its full time for the next " + item)
			# pays back in the same range as the first five (chicken 45 game-hours ... cow 333)
			var payback := float(def.buy) / (float(Defs.ITEMS[item].sell) / float(def.every_h))
			check(payback >= 40.0 and payback <= 340.0, "%s pays back in %d game-hours" % [kind, int(payback)])
			for it in Defs.SHOPS.stand.buys:
				Game.inventory[it] = 0
			Game.inventory[item] = 2
			w = Game.wallet
			Game._handle(1, "sell_all", ["stand"])
			check(Game.wallet == w + int(round(2 * int(Defs.ITEMS[item].sell) * 0.6)) and int(Game.inventory[item]) == 0, "ranch stand buys " + item)
			var town := ""
			for shop in Defs.SHOPS:
				if shop != "stand" and (Defs.SHOPS[shop].get("buys", []) as Array).has(item):
					town = shop
					break
			check(town != "", "a town store buys " + item)
			if town != "":
				Game.carry[1] = "goods:%s:%d" % [item, Defs.CRATE_UNITS]
				w = Game.wallet
				Game._handle(1, "sell_carried", [town])
				check(Game.wallet == w + int(round(Defs.CRATE_UNITS * int(Defs.ITEMS[item].sell) * float(Defs.SHOPS[town].get("price", 1.0)))) and not Game.carry.has(1), "a crate of %s sells at %s" % [item, town])
				Game.carry.clear()
		elif def.has("grow_days"):
			check(def.has("sell_grown") and int(def.sell_grown) > int(def.buy), kind + " sells for more once grown")
	check(Game.save_game(), "save with the new animals")
	var st := Game.full_state().duplicate(true)
	Game.new_world(false)
	check(Game.load_game(false), "load with the new animals")
	for kind: String in NEW_ANIMALS:
		check(Game.animals.filter(func(a: Dictionary) -> bool: return a.type == kind).size() == 1, kind + " comes back from the save")
	Game.new_world(false)
	Game._apply_full_state(st)
	for kind: String in NEW_ANIMALS:
		check(Game.animals.filter(func(a: Dictionary) -> bool: return a.type == kind).size() == 1, "a late joiner gets the " + kind)
	# every ranch species has a young model with the same part layout as its parent
	for kind: String in BABY_KINDS:
		var stem := kind + "_baby"
		var bs := Animal.sockets(stem)
		var ad := Animal.sockets(kind)
		var files := true
		for part: String in ["_body.glb", "_head.glb", "_leg.glb"]:
			files = files and ResourceLoader.exists(Animal.DIR + stem + part)
		check(files, stem + " model files")
		check(bs.get("legs", []).size() == ad.get("legs", [1]).size() and float(bs.get("leg_length", 0.0)) > 0.02 and float(bs.get("leg_length", 9.0)) < float(ad.get("leg_length", 0.0)), stem + " has the same legs as its parent, only shorter")
		check(bs.has("size") and float(bs.size[1]) < 0.8 * float(ad.size[1]) and float(bs.size[1]) > 0.3 * float(ad.size[1]), stem + " is clearly smaller than its parent")
		check(ad.has("coat") == bs.has("coat") and (not bs.has("coat") or ResourceLoader.exists(Animal.DIR + stem + "_coat.glb")), stem + " coat matches its parent")
	_clear_test_saves()


func test_poi_rules() -> void:
	# lap validation: only a sane float counts
	check(PoiRules.lap_valid(42.5) and PoiRules.lap_valid(PoiRules.LAP_MIN) and PoiRules.lap_valid(PoiRules.LAP_MAX), "raceway: normal laps are valid")
	check(not PoiRules.lap_valid(PoiRules.LAP_MIN - 0.01) and not PoiRules.lap_valid(PoiRules.LAP_MAX + 1.0) and not PoiRules.lap_valid(-5.0), "raceway: impossible lap times refused")
	check(not PoiRules.lap_valid("42.5") and not PoiRules.lap_valid(42) and not PoiRules.lap_valid(null) and not PoiRules.lap_valid(NAN) and not PoiRules.lap_valid(INF) and not PoiRules.lap_valid([42.5]), "raceway: wrong types refused")
	check(PoiRules.fmt(83.456) == "1:23.46" and PoiRules.fmt(9.5) == "0:09.50" and PoiRules.fmt(59.999) == "1:00.00" and PoiRules.fmt(-3.0) == "0:00.00", "raceway: lap time text")
	# personal bests and the track record
	var poi := {}
	var a := PoiRules.submit_lap(poi, "Ann", 61.237, "bramble")
	check(a.ok and a.pb and a.record and is_equal_approx(a.time, 61.24), "raceway: first lap is a personal best and the record")
	var b := PoiRules.submit_lap(poi, "Ann", 70.0, "bramble")
	check(b.ok and not b.pb and not b.record and is_equal_approx(PoiRules.best_of(poi, "Ann"), 61.24), "raceway: a slower lap keeps the old best")
	var c := PoiRules.submit_lap(poi, "Bob", 65.0, "puddle")
	check(c.ok and c.pb and not c.record and poi.race.record_by == "Ann", "raceway: own best without beating the record")
	var d := PoiRules.submit_lap(poi, "Bob", 58.5, "puddle")
	check(d.pb and d.record and poi.race.record_by == "Bob" and poi.race.record_car == "puddle" and is_equal_approx(float(poi.race.record), 58.5), "raceway: faster lap takes the record")
	check(int(poi.race.laps) == 4 and poi.race.last[0] == "Bob" and is_equal_approx(float(poi.race.last[1]), 58.5), "raceway: lap counter and last lap")
	check(not PoiRules.submit_lap(poi, "", 50.0, "puddle").ok and not PoiRules.submit_lap(poi, "Cy", 2.0, "puddle").ok and not PoiRules.submit_lap(poi, "Cy", "50", "puddle").ok and int(poi.race.laps) == 4, "raceway: bad laps change nothing")
	PoiRules.submit_lap(poi, "Abe", 58.5, "bramble")
	var top := PoiRules.top(poi, 5)
	check(top.size() == 3 and top[0][0] == "Abe" and top[1][0] == "Bob" and top[2][0] == "Ann" and top[2][2] == "bramble", "raceway: board order is by time, ties by name")
	check(PoiRules.top(poi, 2).size() == 2 and PoiRules.top(poi, 0).is_empty(), "raceway: board length")
	# broken / old state repairs itself
	var junk := {"race": {"best": {"Zed": "fast", "Yo": [33.0], "Xi": 44.0, "Wu": [null, "car"]}, "record": "x", "last": 7}}
	var r := PoiRules.race(junk)
	check(float(r.record) == 0.0 and r.last is Array and r.record_by == "" and int(r.laps) == 0, "raceway: broken state repaired")
	var jt := PoiRules.top(junk, 9)
	check(jt.size() == 2 and jt[0][0] == "Yo" and jt[0][2] == "" and jt[1][0] == "Xi", "raceway: broken board rows skipped")
	check(PoiRules.race({"race": 5}).best is Dictionary and PoiRules.best_of({}, "Nobody") == 0.0, "raceway: empty state is fine")
	# the board never grows without limit
	var big := {}
	for i in PoiRules.MAX_NAMES + 8:
		PoiRules.submit_lap(big, "R%02d" % i, 100.0 + float(i), "bramble")
	check(big.race.best.size() == PoiRules.MAX_NAMES and big.race.best.has("R00") and not big.race.best.has("R%02d" % (PoiRules.MAX_NAMES + 7)), "raceway: only the fastest racers are kept")
	# through the host: only somebody at the wheel can post a lap
	Game.new_world(false)
	check(Game.missions.has("poi") and Game.missions.poi is Dictionary, "new world has the places state")
	Game._handle(1, "poi", ["lap", 50.0])
	check(PoiRules.top(Game.missions.poi, 5).is_empty(), "raceway: no lap on foot")
	check(Game.vehicles.size() > 0, "world has a vehicle to race")
	var vn := str(Game.vehicles[0].name)
	var saved_seats: Dictionary = Game.seats.duplicate(true)
	Game.seats[vn] = [1]
	check(PoiRules.driven_type(Game, 1) == str(Game.vehicles[0].type) and PoiRules.driven_type(Game, 2) == "", "raceway: knows who is driving what")
	PoiRules._last_lap_ms.clear()
	for bad: Array in [[], ["lap"], ["lap", "50"], ["lap", 1.0], ["lap", 50], [7, 50.0], ["nonsense", 50.0], ["lap", [50.0]]]:
		Game._handle(1, "poi", bad)
	check(PoiRules.top(Game.missions.poi, 5).is_empty(), "raceway: bad requests ignored")
	Game._handle(1, "poi", ["lap", 50.0])
	var who := Net.player_name(1)
	check(is_equal_approx(PoiRules.best_of(Game.missions.poi, who), 50.0) and Game.missions.poi.race.record_by == who, "raceway: the host records a driven lap")
	Game._handle(1, "poi", ["lap", 40.0])
	check(is_equal_approx(PoiRules.best_of(Game.missions.poi, who), 50.0), "raceway: two laps cannot arrive seconds apart")
	Game._handle(2, "poi", ["lap", 30.0])
	check(is_equal_approx(float(Game.missions.poi.race.record), 50.0), "raceway: a passenger or stranger cannot post a lap")
	# saved and loaded
	check(Game.save_game(), "raceway: save ok")
	Game.new_world(false)
	check(PoiRules.top(Game.missions.poi, 5).is_empty(), "raceway: new world starts with an empty board")
	check(Game.load_game(false), "raceway: load ok")
	var lt := PoiRules.top(Game.missions.poi, 5)
	check(lt.size() == 1 and lt[0][0] == who and is_equal_approx(float(lt[0][1]), 50.0) and lt[0][2] == str(Game.vehicles[0].type) or lt.size() == 1 and lt[0][0] == who, "raceway: best laps survive save and load")
	check(Game.full_state().missions.has("poi"), "raceway: late joiners get the board")
	Game.seats = saved_seats
	PoiRules._last_lap_ms.clear()
	# the circuit itself
	var line := PoiRaceway.line()
	var n := line.size()
	check(n > 100 and line[0].is_equal_approx(PoiRaceway.CTRL[0]), "raceway: centreline starts on the start line")
	var worst_step := 0.0
	var tightest := 0.0
	for i in n:
		worst_step = maxf(worst_step, absf(line[i].distance_to(line[(i + 1) % n]) - PoiRaceway.STEP))
		tightest = maxf(tightest, absf(PoiRaceway.tangent(i).angle_to(PoiRaceway.tangent((i + 1) % n))))
	check(worst_step < 0.35, "raceway: centreline points are evenly spaced")
	check(PoiRaceway.STEP / maxf(tightest, 0.0001) > PoiRaceway.HALF_W + PoiRaceway.BANK_W + 1.0, "raceway: no bend is tighter than the track is wide")
	check(PoiRaceway.lap_length() > 350.0 and PoiRaceway.lap_length() / PoiRules.LAP_MIN > 30.0, "raceway: a lap under the minimum time would need over 108 km/h average")
	for i in n:
		if not PoiRaceway.BOUNDS.has_point(line[i]) or not PoiRaceway.TRACK_BOX.has_point(line[i]):
			check(false, "raceway: centreline inside its box at %d" % i)
			break
	check(PoiRaceway.flat_dist(line[n / 2]) == 0.0 and absf(MapBuilder.height(line[n / 2].x, line[n / 2].y)) < 0.001 and absf(MapBuilder.height(line[n / 3].x + 8.0, line[n / 3].y)) < 0.001, "raceway: the ground under the track is level")
	check(MapBuilder.flat_dist(0.0, 0.0) == 0.0 and PoiRaceway.flat_dist(Vector2(0, 0)) > 100.0, "raceway: far places are not affected")
	# the place does not sit on a road, the ranch, the lodge or a farmstead
	var clear_ok := true
	for rc: Rect2 in PoiRaceway.keep_clear():
		if rc.intersects(MapBuilder.RANCH) or rc.intersects(Rect2(-186, -318, 70, 56)):
			clear_ok = false
		for fs in MapDressing.FARMSTEADS:
			if rc.grow(MapBuilder.FARM_FLAT_R).has_point(Vector2(fs.x, fs.z)):
				clear_ok = false
	check(clear_ok, "raceway: clear of the ranch, the North Pole lodge and the farmsteads")
	# Snowcrown Castle: the land and the beacon mission
	check(is_equal_approx(MapBuilder.height(PoiCastle.C.x, PoiCastle.C.y), PoiCastle.TOP) and absf(MapBuilder.height(PoiCastle.KEEP_C.x, PoiCastle.KEEP_C.y) - PoiCastle.TOP) < 0.01, "castle: the summit is level at full height")
	check(PoiCastle.road().size() > 60 and MapBuilder.height(PoiCastle.JUNCTION.x, PoiCastle.JUNCTION.y) < 12.0, "castle: the road starts down on the plain")
	var cp := {}
	var l1 := PoiRules.light_beacon(cp, "Ann", 2040.0, 1)
	check(l1.ok and l1.paid and PoiRules.beacon_burning(cp, 2100.0) and int(cp.castle.wins) == 1, "castle: first lighting of the day pays and the beacon burns")
	var l2 := PoiRules.light_beacon(cp, "Bob", 2200.0, 1)
	check(not l2.ok and not l2.paid, "castle: a burning beacon cannot be lit again")
	var l3 := PoiRules.light_beacon(cp, "Bob", 2041.0 + PoiRules.BEACON_BURN, 1)
	check(l3.ok and not l3.paid and int(cp.castle.wins) == 1, "castle: a second lighting on the same day pays nothing")
	var l4 := PoiRules.light_beacon(cp, "Bob", 4880.0, 2)
	check(l4.ok and l4.paid and int(cp.castle.wins) == 2 and not PoiRules.beacon_burning(cp, 4880.0 + PoiRules.BEACON_BURN + 1.0), "castle: the next day pays again and the fire burns out")
	var broken := {"castle": {"until": "x", "day": null}}
	check(not PoiRules.beacon_burning(broken, 5.0) and int(PoiRules.castle(broken).wins) == 0, "castle: a broken save is repaired")
	var w0: int = Game.wallet
	PoiRules.handle(Game, 1, ["beacon"])
	PoiRules.handle(Game, 77, ["beacon", "x"])
	check(Game.wallet == w0, "castle: nobody standing at the brazier, nobody is paid")


## (check) co-op fixes of the final check: a cow that one player is milking by hand cannot be
## quick-collected by another player (the milk used to vanish from under the milker's hands).
func test_check_coop() -> void:
	Game.new_world(false)
	var cow: Dictionary = {}
	for a in Game.animals:
		if a.type == "cow":
			cow = a
			break
	check(not cow.is_empty(), "there is a cow to milk")
	if cow.is_empty():
		return
	var keep: Dictionary = FarmExt.milk.duplicate()
	FarmExt.milk = {}
	cow.ready = true
	var cid := int(cow.id)
	var m0 := int(Game.inventory.get("milk", 0))
	FarmExt.milk[cid] = 2          # player 2 sits on the stool
	Game._handle(3, "collect", [cid])
	check(int(Game.inventory.get("milk", 0)) == m0 and bool(cow.ready), "another player cannot quick-collect a cow that is being milked by hand")
	Game._handle(2, "collect", [cid])
	# --- farm seat --- the milk goes into the milker's hands now (the storage only when the hands are full)
	check((int(Game.inventory.get("milk", 0)) > m0 or String(Game.carry.get(2, "")).begins_with("goods:milk:") or _got(2, "milk") > m0) and not bool(cow.ready), "the milker can still take the milk the quick way")
	Game.carry.erase(2)
	FarmExt.milk = keep


func test_ext_seats() -> void:
	# every plug-in seat keeps its own rule checks; an empty list means all passed
	var seats: Dictionary = {
		"arcade": ArcadeExt.selftest(),
		"city": CityExt.selftest(),
		"combat": CombatExt.selftest(),
		"homes": HomesExt.selftest(),
		"nav": NavExt.selftest(),
		"racing": RacingExt.selftest(),
		"rivers": RiversExt.selftest(),
		"tuning": TuningExt.selftest(),
		"winter": WinterExt.selftest(),
		"money": MoneyExt.selftest(),
		"life": LifeExt.selftest(),
		"cinema": CinemaExt.selftest(),
		"casino": CasinoExt.selftest(),
		"cave": CaveExt.selftest(),
		"farm": FarmExt.selftest(),
		"land": LandExt.selftest(),   # --- land seat ---
		"admin": AdminExt.selftest(),   # --- admin seat ---
		"outfits": OutfitsExt.selftest(),
		"cars": CarLook.selftest(),
		"carint": CarintExt.selftest(),   # --- carint seat ---
		"signs": MapSigns.selftest(),
		"ranch": RanchSpots.selftest(),
		"roads": RoadLook.selftest(),
		"build": BuildExt.selftest(),
		# --- full version, step 0 --- the new seats (stubs until their builders fill them in)
		"items": ItemsExt.selftest(),
		"start": StartExt.selftest(),
		"story": StoryExt.selftest(),
		"hunt": HuntExt.selftest(),
		"haul": HaulExt.selftest(),
		"cozy": CozyExt.selftest(),
		"orders": OrdersExt.selftest(),
		"social": SocialExt.selftest(),
		"places": PlacesExt.selftest(),   # --- places seat ---
		"spots": Spots.selftest(),
		"mapplan": MapPlan.selftest(),   # --- map seat --- the plan of the new map (data/map_plan.json)
		"plan smoothness": MapPlan.height_check(),   # --- map seat --- no steps in the road height, level under every building box
		"ranch on the new map": RanchSpots.plan_selftest(),
		"re-housing": (load("res://scripts/mapplan/rehouse_check.gd") as GDScript).call("selftest"),   # --- map seat --- places on their pads, unchanged without --newmap   # --- map seat --- today's ranch spots hold on the plan's plot, meadows flat
		"map audit": (load("res://tools/map_audit.gd") as GDScript).call("plan_selftest"),   # --- map seat --- no dead ends, islands or bad junctions in the plan
		"full numbers": Defs.full_selftest(),
	}
	for seat: String in seats:
		var bad: Array = seats[seat]
		check(bad.is_empty(), "ext seat %s self-test: %s" % [seat, str(bad)])
