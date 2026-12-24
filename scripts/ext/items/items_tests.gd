class_name ItemsTests
extends RefCounted
## Items seat: rule checks without a world (unit tests, `--shot ext_items_test`). Peers 1 and 2 are two
## players standing at fixed test spots; the host's own functions are called the way requests call them.

static var _bad: Array = []


static func _check(ok: bool, what: String) -> void:
	if not ok:
		_bad.append("items: " + what)


static func _wood_total() -> int:
	var n := 0
	for id: int in (ItemsExt.by_kind.get("wood", {}) as Dictionary):
		n += int(ItemsExt.rows[id][ItemsExt.I_QTY])
	for peer: int in [1, 2]:
		var h := ItemsExt.held(peer)
		if not h.is_empty() and String(h[0]) == "wood":
			n += int(h[1])
	return n


static func run() -> Array:
	_bad = ItemsDefs.selftest()
	# keep the real game state out of it
	var keep_state := ItemsExt.state()
	var keep_carry: Dictionary = Game.carry.duplicate()
	var keep_inv: Dictionary = Game.inventory.duplicate()
	var keep_bp: Dictionary = Game.backpacks.duplicate(true)
	var keep_hub: Node = ItemsExt.hub
	ItemsExt.hub = null
	ItemsExt._quiet = true
	Game.carry.clear()
	ItemsExt.apply_state({})
	# far from the barn (no storage in reach), on open ground
	var o := Spots.at("barn_site") + Vector3(400.0, 0.0, 400.0)
	o.y = MapBuilder.height(o.x, o.z)
	ItemsExt._test_pos = {1: o + Vector3(0, 0, 1.0), 2: o + Vector3(0.5, 0, 1.0)}

	# --- spawn, count, take, add: "A sets down 3 planks, B adds them to a pile of 37 and it reads 40"
	var pile := ItemsExt.spawn("wood", 37, o)
	_check(pile > 0 and int(ItemsExt.row_of(pile)[ItemsExt.I_QTY]) == 37, "spawn makes a pile of 37 planks")
	_check(ItemsExt.count_near(o, "wood") == 37 and ItemsExt.count_near(o + Vector3(100, 0, 0), "wood") == 0, "count_near counts the pile, and nothing from 100 m away")
	_check(ItemsExt.spawn("no_such_kind", 1, o) == 0 and ItemsExt.spawn("wood", 0, o) == 0, "spawn refuses an unknown kind and nothing")
	_check(ItemsExt.give(1, "wood", 3) and ItemsExt.held(1) == ["wood", 3, 0] and String(Game.carry.get(1, "")) == "item:wood:3", "give puts 3 planks into A's hands")
	_check(not ItemsExt.give(1, "log", 1), "give refuses when the hands hold something else")
	# A walks 6 m away and sets them down: a new small pile (too far from the big one to join it)
	ItemsExt._test_pos[1] = o + Vector3(6.0, 0, 0)
	_check(ItemsExt.drop(1) and ItemsExt.held(1).is_empty(), "X sets the planks down and empties the hands")
	var small := ItemsExt.nearest(o + Vector3(6.0, 0, -0.95), "wood", 1.0)
	_check(small > 0 and small != pile and int(ItemsExt.row_of(small)[ItemsExt.I_QTY]) == 3, "the 3 planks lie where A stood, as their own pile")
	# B picks them up and adds them to the big pile
	ItemsExt._test_pos[2] = o + Vector3(6.0, 0, 0.5)
	_check(ItemsExt.take(2, small) and ItemsExt.held(2) == ["wood", 3, 0] and not ItemsExt.rows.has(small), "B picks the 3 planks up; the small pile is gone")
	_check(not ItemsExt.add(2, pile) and ItemsExt.held(2) == ["wood", 3, 0], "from 6 m away the host refuses B's add")
	ItemsExt._test_pos[2] = o + Vector3(0.5, 0, 1.0)
	_check(ItemsExt.add(2, pile) and int(ItemsExt.row_of(pile)[ItemsExt.I_QTY]) == 40 and ItemsExt.held(2).is_empty(), "B adds them: the pile reads 40")
	_check(ItemsExt.give(2, "wood", 2) and not ItemsExt.add(2, pile) and ItemsExt.held(2) == ["wood", 2, 0], "a full pile takes no more; B keeps his planks")
	# X next to the full pile starts a second pile instead of losing anything
	_check(ItemsExt.drop(2) and ItemsExt.held(2).is_empty() and _wood_total() == 42, "X beside a full pile starts a new pile; 42 planks in all")
	# reach: from far away the host says no
	ItemsExt._test_pos[1] = o + Vector3(30.0, 0, 0)
	_check(not ItemsExt.take(1, pile) and ItemsExt.held(1).is_empty(), "the host refuses a pick-up from 30 m away")
	ItemsExt._test_pos[1] = o + Vector3(0, 0, 1.0)
	_check(ItemsExt.take(1, pile) and ItemsExt.held(1) == ["wood", 3, 0] and int(ItemsExt.row_of(pile)[ItemsExt.I_QTY]) == 37, "empty hands take one hand-load (3) from the pile")
	_check(_wood_total() == 42, "nothing is lost or doubled (42 planks)")
	ItemsExt.take_held(1)

	# --- two players, one thing: only one gets it
	var bucket := ItemsExt.spawn("bucket", 1, o + Vector3(0, 0, 2.0), 0.0, 1)
	var got1 := ItemsExt.take(1, bucket)
	var got2 := ItemsExt.take(2, bucket)
	_check(got1 and not got2 and ItemsExt.held(1) == ["bucket", 1, 1] and ItemsExt.held(2).is_empty() and not ItemsExt.rows.has(bucket), "two players press E on one bucket: exactly one gets it (with its water)")
	_check(ItemsExt.set_held_data(1, 2) and ItemsExt.held(1) == ["bucket", 1, 2], "the held bucket's fill can change")
	_check(ItemsExt.take_held(1) == ["bucket", 1, 2] and ItemsExt.held(1).is_empty() and ItemsExt.take_held(1).is_empty(), "take_held empties the hands once")

	# --- old carry words become things too (drop_carry no longer deletes)
	Game.carry[1] = "goods:egg:5"
	_check(ItemsExt.held(1) == ["c:egg", 5, 0] and ItemsExt.drop(1), "a crate of 5 eggs can be set down")
	var crate := ItemsExt.nearest(o + Vector3(0, 0, 0.05), "c:egg", 4.0)
	_check(crate > 0 and ItemsExt.take(2, crate) and String(Game.carry.get(2, "")) == "goods:egg:5", "the friend picks the crate up and holds the same crate of 5 eggs")
	ItemsExt.take_held(2)

	# --- consume_near: nearest piles first, then the storage when the barn is near
	ItemsExt.apply_state({})
	var a := ItemsExt.spawn("stone", 4, o)
	var b := ItemsExt.spawn("stone", 10, o + Vector3(12, 0, 0))
	_check(ItemsExt.consume_near(o, "stone", 6) == 6 and not ItemsExt.rows.has(a) and int(ItemsExt.row_of(b)[ItemsExt.I_QTY]) == 8, "a site takes 6 stone: the near pile first, then the next")
	_check(ItemsExt.consume_near(o, "stone", 50) == 8 and ItemsExt.count_near(o, "stone") == 0, "it never takes more than there is (8 of 50)")
	var barn := Spots.at("barn_site")
	Game.inventory["stone"] = 5
	ItemsExt.spawn("stone", 2, barn + Vector3(3, 0, 3))
	_check(ItemsExt.count_near(barn, "stone") == 7 and ItemsExt.consume_near(barn, "stone", 6) == 6 and int(Game.inventory.get("stone", 0)) == 1, "near the barn the storage counts too and is used after the piles")
	Game.inventory = keep_inv.duplicate()

	# --- more than one pile holds becomes several piles
	ItemsExt.apply_state({})
	var first := ItemsExt.spawn("wood", 95, o)
	_check(first > 0 and ItemsExt.rows.size() == 3 and ItemsExt.count_near(o, "wood") == 95, "95 planks become three piles (40, 40, 15)")

	# --- save and late join: the packed state comes back the same, also through a JSON file
	ItemsExt.spawn("bucket", 1, o + Vector3(3, 0, 3), 1.25, 1)
	ItemsExt.spawn("c:egg", 5, o + Vector3(4, 0, 3))
	var before := ItemsExt.rows.duplicate(true)
	var st := ItemsExt.state()
	var via_net: Variant = bytes_to_var(var_to_bytes(st))
	var via_file: Variant = JSON.parse_string(JSON.stringify(st))
	for pass_name: String in ["late join", "save file"]:
		var src: Variant = via_net if pass_name == "late join" else via_file
		ItemsExt.apply_state({})
		ItemsExt.apply_state(src if src is Dictionary else {})
		var same := ItemsExt.rows.size() == before.size()
		for id: int in before:
			var r0: Array = before[id]
			var r1: Array = ItemsExt.rows.get(id, [])
			if r1.is_empty() or String(r1[1]) != String(r0[1]) or int(r1[2]) != int(r0[2]) or int(r1[8]) != int(r0[8]) or String(r1[7]) != String(r0[7]) \
					or absf(float(r1[3]) - float(r0[3])) > 0.011 or absf(float(r1[4]) - float(r0[4])) > 0.011 or absf(float(r1[5]) - float(r0[5])) > 0.011 or absf(float(r1[6]) - float(r0[6])) > 0.002:
				same = false
		_check(same and ItemsExt.next_id > 5, "%s: every item comes back with its kind, count, place, turn and data (%d of %d)" % [pass_name, ItemsExt.rows.size(), before.size()])
	# garbage in a state or a change list is dropped, never crashes
	ItemsExt.apply_state({"v": 1, "next": "x", "veh": [3, "V1"], "k": {"wood": [1, 5, 0, 0, 0, 0, 0, 0, 2, "a", 0, 0, 0, 0, 0, 0, 3, 5000, 0, 0, 0, 0, 0, 0], "BAD KIND": [1, 1, 0, 0, 0, 0, 0, 0], 7: [], "log": "no"}})
	_check(ItemsExt.rows.size() == 1 and ItemsExt.rows.has(1), "a broken state keeps only the rows that make sense (%d)" % ItemsExt.rows.size())
	_check(ItemsExt._clean_row([5, "wood", 3, 1.0, 2.0, 3.0, 0.5, "", 0]).size() == 9 and ItemsExt._clean_row([5, "wood", 0, 1.0, 2.0, 3.0, 0.5, "", 0]).is_empty()
		and ItemsExt._clean_row([5, "wood", 3, NAN, 2.0, 3.0, 0.5, "", 0]).is_empty() and ItemsExt._clean_row([5, "Wood!", 3, 1.0, 2.0, 3.0, 0.5, "", 0]).is_empty()
		and ItemsExt._clean_row([5, "wood", 3, 1.0, 2.0, 3.0, 0.5, "h:1", 0]).is_empty() and ItemsExt._clean_row(["5", "wood", 3, 1.0, 2.0, 3.0, 0.5, "", 0]).is_empty()
		and ItemsExt._clean_row([5, "wood", 3, 1.0, 2.0, 3.0, 0.5, "v:V100:2", 0]).size() == 9, "a change list row is checked: types, count, numbers, kind word, place")

	# --- hands are saved as things at the feet; a leaver's load is set down
	ItemsExt.apply_state({})
	Game.carry[1] = "item:log:1"
	var d := {"ext": {"items": ItemsExt.state()}}
	ItemsExt.save_held(d)
	ItemsExt.apply_state(JSON.parse_string(JSON.stringify(d.ext.items)))
	_check(ItemsExt.count_near(o, "log") == 1 and ItemsExt.held(1) == ["log", 1, 0], "saving writes the held log as a log at the feet (and the hands keep it in the running game)")
	ItemsExt.apply_state({})
	ItemsExt.on_peer_left(1)
	_check(ItemsExt.count_near(o, "log") == 1, "a player who leaves with a log leaves the log behind")
	Game.carry.clear()

	# --- small things go into the backpack and stack there
	Game.backpacks[1] = {"cap": 3, "items": []}
	_check(ItemsExt.give(1, "scrap", 4) and Game.backpack_items(1) == ["item:scrap:4"] and ItemsExt.held(1).is_empty(), "4 scrap go into the backpack")
	_check(ItemsExt.give(1, "scrap", 8) and Game.backpack_items(1) == ["item:scrap:10", "item:scrap:2"], "8 more top the stack up to 10 and start a second one")
	Game.backpacks.erase(1)
	_check(Game.backpack_cap(1) == 6 and ItemsExt.give(1, "scrap", 3) and Game.backpack_items(1) == ["item:scrap:3"] and ItemsExt.held(1).is_empty(), "everyone has six pockets: small things go there without buying a backpack")
	Game.backpacks[1] = {"cap": 6, "items": ["food:pie:3", "food:pie:3", "food:pie:3", "food:pie:3", "food:pie:3", "item:scrap:9"]}
	_check(ItemsExt.give(1, "scrap", 4) and Game.backpack_items(1)[5] == "item:scrap:10" and ItemsExt.held(1) == ["scrap", 3, 0], "a full backpack: the stack is topped up, the rest comes into the hands")
	_check(not ItemsExt.give(1, "old_coin", 1) and ItemsExt.held(1) == ["scrap", 3, 0], "full hands and a full backpack: give says no and changes nothing")
	Game.carry[1] = "item:scrap:10"
	Game.backpacks[1] = {"cap": 6, "items": ["item:scrap:4"]}
	Game._stash(1)
	_check(Game.backpack_items(1) == ["item:scrap:10", "item:scrap:4"] and ItemsExt.held(1).is_empty(), "Z with 10 scrap: the stack of 4 is filled to 10, the other 4 start a new stack")
	Game.carry[1] = "item:wood:3"
	Game._stash(1)
	_check(ItemsExt.held(1) == ["wood", 3, 0], "planks do not go into a backpack")
	Game.carry.clear()

	# --- sell_from: hands and backpack by product
	Game.backpacks[1] = {"cap": 3, "items": ["item:egg:12", "goods:egg:5", "food:pie:3"]}
	Game.carry[1] = "goods:milk:5"
	var sold := ItemsExt.sell_from(1, "", ["egg", "milk"])
	_check(int(sold.get("egg", 0)) == 17 and int(sold.get("milk", 0)) == 5 and Game.backpack_items(1) == ["food:pie:3"] and ItemsExt.held(1).is_empty(), "sell_from takes eggs and milk from hands and backpack (17 eggs, 5 milk) and leaves the pie")
	Game.backpacks.erase(1)

	# --- the pickup bed: slots, topping up, taking out, unloading everything, selling from the bed
	ItemsExt.apply_state({})
	var keep_veh: Array = Game.vehicles.duplicate()
	Game.vehicles.append({"name": "VT1", "type": "bramble", "color": "#aa3333", "x": o.x, "y": o.y, "z": o.z, "yaw": 0.0, "fuel": 1.0})
	var total := ItemsExt.slots_of("VT1")
	_check(total >= 6, "the test pickup has slots (%d)" % total)
	Game.carry[1] = "item:wood:3"
	_check(ItemsExt.load_bed(1, "VT1") and ItemsExt.held(1).is_empty() and ItemsExt.load_of("VT1") == [["wood", 3, 0]] and ItemsExt.slots_used("VT1") == 1, "3 planks go into the first slot")
	for i in 2:
		Game.carry[1] = "item:wood:3"
		ItemsExt.load_bed(1, "VT1")
	_check(ItemsExt.slots_used("VT1") == 2 and ItemsExt.count_near(o, "wood") == 0, "9 planks fill one slot (8) and start the next; a load is not a pile on the ground")
	Game.carry[1] = "item:barrel:1"
	_check(ItemsExt.load_bed(1, "VT1") and ItemsExt.slots_used("VT1") == 4, "a heavy barrel takes two slots")
	Game.carry[1] = "goods:egg:5"
	_check(ItemsExt.load_bed(1, "VT1") and ItemsExt.slots_used("VT1") == 5, "a crate of eggs takes one slot")
	var free_slots := total - ItemsExt.slots_used("VT1")
	for i in free_slots:
		Game.carry[1] = "item:bucket:1"
		ItemsExt.load_bed(1, "VT1")
	Game.carry[1] = "item:lantern:1"
	_check(ItemsExt.slots_used("VT1") == total and not ItemsExt.load_bed(1, "VT1") and ItemsExt.held(1) == ["lantern", 1, 0], "a full bed takes no more; the lantern stays in the hands")
	Game.carry.clear()
	var via: Variant = bytes_to_var(var_to_bytes(ItemsExt.state()))
	var load_before := ItemsExt.load_of("VT1").size()
	ItemsExt.apply_state({})
	ItemsExt.apply_state(via)
	_check(ItemsExt.load_of("VT1").size() == load_before and ItemsExt.slots_used("VT1") == total, "the load comes back for a late joiner, slot by slot")
	var sold_bed := ItemsExt.sell_from(1, "VT1", ["egg"])
	_check(int(sold_bed.get("egg", 0)) == 5 and ItemsExt.slots_used("VT1") == total - 1, "sell_from takes the crate of 5 eggs off the bed")
	_check(ItemsExt.unload(1, "VT1") and ItemsExt.held(1) == ["bucket", 1, 0], "E at the back takes the last thing loaded")
	ItemsExt.take_held(1)
	var slots_left := ItemsExt.slots_used("VT1")
	_check(ItemsExt.unload_all(1, "VT1") > 0 and ItemsExt.load_of("VT1").is_empty() and ItemsExt.count_near(o, "wood") == 9 and ItemsExt.count_near(o, "barrel") == 1, "unload all: 9 planks and the barrel lie on the ground, the bed is empty (%d slots were full)" % slots_left)
	# old shop crates in a vehicle (Game.goods) are item rows now; the old list mirrors the rows
	ItemsExt.apply_state({})
	var keep_goods: Dictionary = Game.goods.duplicate(true)
	Game.goods["VT1"] = ["goods:carrot:5"]
	Game._broadcast_goods("VT1")
	_check(ItemsExt.load_of("VT1") == [["c:carrot", 5, 0]] and Game.goods.get("VT1", []) == ["goods:carrot:5"] and Game.cargo_used("VT1") == 1, "an old-style crate loaded into a vehicle is an item in a slot")
	(Game.goods["VT1"] as Array).append("goods:feed:3")
	Game._broadcast_goods("VT1")
	_check(ItemsExt.load_of("VT1").size() == 2 and (Game.goods.get("VT1", []) as Array).size() == 2 and Game.cargo_used("VT1") == 2, "a second crate: two slots, the old list shows both")
	Game.carry[1] = "item:wood:3"
	ItemsExt.load_bed(1, "VT1")
	_check((Game.goods.get("VT1", []) as Array).size() == 2 and Game.cargo_used("VT1") == 3, "planks beside them take a slot but are not in the old crate list")
	Game.goods["VT1"] = ["goods:feed:3"]
	Game._broadcast_goods("VT1")
	_check(ItemsExt.load_of("VT1").size() == 2 and ItemsExt.sell_from(1, "VT1", ["feed"]).get("feed", 0) == 3 and not Game.goods.has("VT1"), "selling a crate the old way removes its row; sell_from takes the last crate and the old list is empty")
	ItemsExt.apply_state({})
	Game.goods = keep_goods
	Game.vehicles = keep_veh
	Game.carry.clear()

	# --- hand-over (G then E), carrying a heavy thing together, the storage door
	ItemsExt.apply_state({})
	ItemsExt._test_pos = {1: o + Vector3(0, 0, 1.0), 2: o + Vector3(1.0, 0, 1.0)}
	Game.carry[1] = "goods:egg:5"
	_check(ItemsExt.offer(1, 2) and ItemsExt.offers.has(2) and ItemsExt.held(1) == ["c:egg", 5, 0], "G: the crate is offered, it is still in the giver's hands")
	_check(ItemsExt.accept(2) and String(Game.carry.get(2, "")) == "goods:egg:5" and ItemsExt.held(1).is_empty() and not ItemsExt.offers.has(2), "E: the friend has the crate, the giver's hands are empty")
	_check(not ItemsExt.accept(2), "an offer is taken once")
	Game.carry[1] = "item:log:1"
	_check(not ItemsExt.offer(1, 2) and ItemsExt.held(1) == ["log", 1, 0], "a friend with full hands is not offered anything")
	Game.carry.erase(2)
	ItemsExt._test_pos[2] = o + Vector3(20.0, 0, 1.0)
	_check(not ItemsExt.offer(1, 2), "no hand-over across 20 m")
	ItemsExt._test_pos[2] = o + Vector3(1.0, 0, 1.0)
	_check(ItemsExt.offer(1, 2), "next to each other the log can be offered")
	Game.carry[1] = "item:stone:2"
	_check(not ItemsExt.accept(2) and ItemsExt.held(1) == ["stone", 2, 0] and ItemsExt.held(2).is_empty(), "the giver swapped his load after offering: nothing changes hands")
	Game.carry.clear()
	Game.carry[1] = "item:barrel:1"
	_check(ItemsCarry.is_heavy("item:barrel:1") and not ItemsCarry.may_run("item:barrel:1") and ItemsCarry.may_run("goods:egg:5") and not ItemsCarry.may_run("item:wood:3"), "a barrel is heavy; planks are walked; old crates run as before")
	_check(ItemsExt.helper_of(1) == 0 and ItemsExt.help(2, 1) and ItemsExt.helper_of(1) == 2 and String(Game.carry.get(2, "")) == "help:1", "E on the friend with the barrel: two carry it")
	_check(ItemsExt.held(2).is_empty(), "the helper holds no thing of his own")
	ItemsExt.on_carry_changed(1, "")
	_check(not Game.carry.has(2), "when the barrel is set down the helper's hands are free again")
	Game.carry[1] = "item:wood:3"
	_check(not ItemsExt.help(2, 1), "planks need no helper")
	Game.inventory["wood"] = 10
	ItemsExt._test_pos[1] = Spots.at("parking") + Vector3(1.0, 0, 1.0)
	_check(ItemsExt.store(1) and int(Game.inventory.get("wood", 0)) == 13 and ItemsExt.held(1).is_empty(), "at the barn 3 planks go into the ranch storage (13)")
	Game.carry[1] = "item:bucket:1"
	_check(not ItemsExt.store(1) and ItemsExt.held(1) == ["bucket", 1, 0], "a bucket does not go into the storage")
	Game.carry.clear()
	_check(ItemsExt.take_stored(1, "wood", 5) and int(Game.inventory.get("wood", 0)) == 8 and ItemsExt.held(1) == ["wood", 3, 0] and ItemsExt.count_near(ItemsExt._test_pos[1], "wood", 3.0) == 2, "5 planks out of the storage: 3 in the hands, 2 at the feet, 8 left inside")
	_check(not ItemsExt.take_stored(1, "wood", 50), "the storage does not give more than it has")
	ItemsExt._test_pos[1] = o + Vector3(0, 0, 1.0)
	Game.carry[1] = "item:wood:3"
	_check(not ItemsExt.store(1) and ItemsExt.held(1) == ["wood", 3, 0], "far from any storage door nothing is stored")
	Game.carry.clear()
	Game.inventory = keep_inv.duplicate()
	ItemsExt._test_pos = {1: o + Vector3(0, 0, 1.0), 2: o + Vector3(0.5, 0, 1.0)}

	# --- another seat gives a placed thing its own E (a chair to sit on, a carcass to skin, a storage chest)
	ItemsExt.apply_state({})
	var used: Array = []
	ItemsExt.register_kind("t_chair", {"name": "Test chair", "size": "hand", "unit": Vector3(0.5, 0.9, 0.5),
		"prompt": func(_pl: Player, row: Array) -> String: return "E: Sit down" if int(row[ItemsExt.I_DATA]) == 0 else "",
		"use": func(_pl: Player, row: Array) -> void: used.append(int(row[ItemsExt.I_ID]))})
	ItemsExt.register_kind("t_chest", {"name": "Test chest", "size": "heavy", "fixed": true, "storage": true, "unit": Vector3(0.9, 0.6, 0.5)})
	var chair := ItemsExt.spawn("t_chair", 1, o)
	var chest := ItemsExt.spawn("t_chest", 1, o + Vector3(3.0, 0, 0))
	_check(chair > 0 and chest > 0 and ItemsWorld.use_line(null, "", "Me", chair) == ["use", "E: Sit down   (hold E: pick it up)"], "a kind's own line shows at the thing: %s" % str(ItemsWorld.use_line(null, "", "Me", chair)))
	_check(ItemsWorld.use_line(null, "item:wood:3", "Me", chair) == ["use", "E: Sit down"], "with full hands the line is the same, without the pick-up hint")
	_check(ItemsWorld.do_use(null, chair) and used == [chair] and not ItemsWorld.do_use(null, chest), "E runs the kind's own use with the row; a kind without one has none")
	ItemsExt.set_data(chair, 1)
	_check(ItemsWorld.use_line(null, "", "Me", chair) == ["take", "E: Pick up the test chair"], "when the kind has nothing to say, E is the plain pick-up again: %s" % str(ItemsWorld.use_line(null, "", "Me", chair)))
	_check(ItemsWorld.use_line(null, "", "Me", chest) == ["", ""] and ItemsWorld.use_line(null, "item:wood:3", "Me", chest) == ["store", "E: Put 3 planks into the ranch storage"] and ItemsWorld.use_line(null, "item:bucket:1", "Me", chest) == ["", ""],
		"a fixed storage chest: nothing with empty hands, planks go into the storage, a bucket does not")
	ItemsExt._test_pos[1] = o + Vector3(3.0, 0, 1.0)
	_check(not ItemsExt.take(1, chest) and ItemsExt.rows.has(chest) and ItemsExt.near(1, chest) and not ItemsExt.near(2, chest, 0.2) and not ItemsExt.near(1, 99999), "the host never lets E pick up a fixed thing; near() says who stands at what")
	Game.inventory["wood"] = 0
	Game.carry[1] = "item:wood:3"
	_check(ItemsExt.store(1) and int(Game.inventory.get("wood", 0)) == 3 and ItemsExt.held(1).is_empty(), "standing at the chest, E puts the planks into the ranch storage")
	ItemsExt._test_pos[1] = o + Vector3(0, 0, 1.0)
	_check(ItemsExt.take(1, chair) and ItemsExt.held(1) == ["t_chair", 1, 1], "a thing that is not fixed can still be carried away (with its data)")
	_check(ItemsExt.remove(chest) and not ItemsExt.rows.has(chest), "the seat that owns a fixed thing removes it")
	Game.carry.clear()
	Game.inventory = keep_inv.duplicate()
	ItemsExt.kinds.erase("t_chair")
	ItemsExt.kinds.erase("t_chest")
	ItemsDefs.forget("t_chair")
	ItemsDefs.forget("t_chest")
	ItemsExt._test_pos = {1: o + Vector3(0, 0, 1.0), 2: o + Vector3(0.5, 0, 1.0)}

	# --- how things are held: a bucket hangs from the hand, planks lie on the shoulder one on another
	_check(ItemsCarry.hangs("item:bucket:1:1") and ItemsCarry.hangs("item:lantern:1") and not ItemsCarry.hangs("item:hay_bale:1") and ItemsCarry.on_shoulder("item:wood:3") and not ItemsCarry.on_shoulder("item:bucket:1"), "bucket and lantern hang from the hand, planks ride on the shoulder, a hay bale is hugged")
	var three := ItemsDefs.carry_node("wood", 3)
	var ys: Array = []
	for ch: Node in three.get_children():
		ys.append(snappedf((ch as Node3D).position.y, 0.001))
	_check(ys.size() == 3 and float(ys[1]) > float(ys[0]) and float(ys[2]) > float(ys[1]) and is_equal_approx((three.get_child(0) as Node3D).position.x, (three.get_child(2) as Node3D).position.x), "3 planks in the hands lie one on another (heights %s)" % str(ys))
	three.free()

	# --- the budget: 600 rows, then a clear "no"
	ItemsExt.apply_state({})
	for i in ItemsExt.MAX_ROWS:
		ItemsExt._new("bucket", 1, o + Vector3(float(i % 30) * 2.0, 0, float(i / 30) * 2.0 + 10.0), 0.0, "", 0)
	_check(ItemsExt.rows.size() == ItemsExt.MAX_ROWS and ItemsExt.spawn("bucket", 1, o) == 0, "the 601st loose thing is refused")
	Game.carry[1] = "item:lantern:1"
	_check(not ItemsExt.drop(1) and ItemsExt.held(1) == ["lantern", 1, 0], "with 600 things lying around X keeps the lantern in the hands")
	var bytes := var_to_bytes(ItemsExt.state()).size()
	_check(bytes < 24000, "600 rows are %d bytes for a late joiner (under 24000)" % bytes)

	# put everything back
	Game.carry = keep_carry
	Game.inventory = keep_inv
	Game.backpacks = keep_bp
	ItemsExt._test_pos = {}
	ItemsExt._quiet = false
	ItemsExt.apply_state(keep_state)
	ItemsExt.hub = keep_hub
	return _bad
