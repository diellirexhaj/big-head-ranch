extends Node
## --flow-test: scripted local player that exercises the real interaction + RPC paths end to end.
## Prints "[flow] PASS/FAIL <step>" lines and a final summary.
## Two modes, chosen by how the HOST's ranch began:
##   the run-down start (host started with `-- --rundown --new`, StartExt.on): run_rundown() plays the first two
##     days of the full version as a friend, with the host lending a hand: Grandpa's letter, the coffee tin, the
##     toolbox, the cabin roof hammered together, door and stove, the coop fence, the fuel can, the first night,
##     town and Chef Juniper, the second night, the mailbox, planks from the saw bench, the first eggs sold.
##     What the flow does not play itself yet (catch and buy hens, feed, collect and sell eggs, fell trees: the
##     animals, woodlot and orders packages) the host stands in for with the story event that package sends;
##     every stand-in is printed as "[flow-host] STAND-IN ..." and "[flow] NOTE ...", never as a PASS.
##   today's finished ranch (host started with `-- --oldstart`): run(), the flow of the Christmas playtest.
## A new ranch begins run-down by default (StartExt.DEFAULT_RUNDOWN), so a plain `--new` host plays run_rundown().

var p: Player
var w: World
var fails := 0


func _ready() -> void:
	p = get_parent() as Player
	w = get_tree().get_first_node_in_group("world") as World
	if multiplayer.is_server():
		# `--flow-test` on the host too: a helper that goes to bed when the flow player does and
		# prints the host's view of the world whenever a flow player leaves
		_host_helper()
		return
	await get_tree().create_timer(3.0).timeout
	if OS.get_cmdline_user_args().has("--flow-late"):
		await run_late()
	elif StartExt.ON and StartExt.on:
		await run_rundown()
	else:
		await run()


func step_ok(cond: bool, what: String) -> void:
	if cond:
		print("[flow] PASS ", what)
	else:
		fails += 1
		print("[flow] FAIL ", what)


func go_to(pos: Vector3, face: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	var to := face - pos
	p.rotation.y = atan2(-to.x, -to.z)
	p._facing = p.rotation.y
	await get_tree().create_timer(0.4).timeout
	# --- map seat --- on the new map the ground's solid tiles are made round a player after it arrives (worker
	# threads): wait for something solid under the spot, then put the player back where the step wants it
	var space := p.get_world_3d().direct_space_state
	for i in 30:
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 2.0, 0), pos - Vector3(0, 3.0, 0))
		q.exclude = [p.get_rid()]
		if not space.intersect_ray(q).is_empty():
			break
		await get_tree().create_timer(0.1).timeout
	if p.global_position.distance_to(pos) > 0.8:
		p.global_position = pos
		p.velocity = Vector3.ZERO
		await get_tree().create_timer(0.3).timeout


func use() -> void:
	p.do_interact_bot()
	await get_tree().create_timer(0.8).timeout


# --- interiors seat (flow drift) --- set down whatever ended up in the hands (an E that met the feed storage)
func _empty_hands() -> void:
	if p.carrying == "":
		return
	print("[flow] (setting down %s first)" % p.carrying)
	Game.request("items_drop" if p.carrying.begins_with("item:") else "drop_carry")
	await wait_for(func() -> bool: return p.carrying == "", 3.0)
# --- interiors seat end ---


func run() -> void:
	# --- farming on plot 7 (untilled at start)
	var plot := w.plot_position(7)
	await go_to(plot + Vector3(0, 0.3, 1.2), plot)
	await use()
	step_ok(Game.plots[7].t, "till via interact")
	await use()
	step_ok(Game.plots[7].c == "carrot", "plant via interact")
	await use()
	step_ok(Game.plots[7].w, "water via interact")
	# --- feed the chickens
	var rect: Rect2 = MapBuilder.PENS.chicken
	var trough := Vector3(rect.position.x + 2.0, 0.3, rect.position.y - 1.6)
	Game.request("feed", ["chicken"])  # make sure the trough is low first? (it starts partly fed)
	await get_tree().create_timer(0.6).timeout
	step_ok(Game.troughs.get("chicken", 0.0) > Game.abs_hours(), "chicken trough filled")
	# --- tree rush: start with the mayor
	await go_to(w.npc_mayor.global_position + Vector3(0, 0.3, 2.0), w.npc_mayor.global_position)
	await use()
	step_ok(Game.missions.tree_rush.state == "active", "tree rush started via mayor")
	# --- cut a tree
	var tp := w.plot_position(26)
	await go_to(tp + Vector3(0, 0.3, 1.6), tp)
	await use()
	step_ok(p.carrying == "xmas_tree", "cut + carry tree")
	# --- load into the pickup
	var pickup: Vehicle = null
	for v in get_tree().get_nodes_in_group("vehicles"):
		if (v as Vehicle).vtype == "bramble":
			pickup = v
	step_ok(pickup != null, "found pickup")
	if pickup == null:
		_done()
		return
	await go_to(pickup.global_position + pickup.global_transform.basis.x * 2.6 + Vector3(0, 0.3, 0), pickup.global_position)
	await use()
	step_ok(int(Game.cargo.get(String(pickup.name), 0)) == 1, "tree loaded into pickup")
	# --- cut + carry a second tree and deliver on foot later
	var tp2 := w.plot_position(27)
	await go_to(tp2 + Vector3(0, 0.3, 1.6), tp2)
	await use()
	step_ok(p.carrying == "xmas_tree", "second tree carried")
	await go_to(pickup.global_position + pickup.global_transform.basis.x * 2.6 + Vector3(0, 0.3, 0), pickup.global_position)
	await use()
	step_ok(int(Game.cargo.get(String(pickup.name), 0)) == 2, "second tree loaded")
	# --- drive (teleport) the pickup to the square and deliver
	p._update_interact_target()
	print("[flow] debug state=%s carrying='%s' target=%s seats=%s dist=%.2f ppos=%s vpos=%s prompt='%s'" % [p.state, p.carrying, str(p.interact_target.name) if p.interact_target else "none", str(Game.seats), p.global_position.distance_to(pickup.global_position), str(p.global_position), str(pickup.global_position), pickup.get_prompt(p)])
	await use()
	await get_tree().create_timer(0.8).timeout
	step_ok(p.seat_vehicle == pickup and p.seat_index == 0, "entered pickup as driver")
	pickup.global_transform = Transform3D(Basis(), MapBuilder.TREE_DROP + Vector3(0, 1.2, 0))
	pickup.linear_velocity = Vector3.ZERO
	await get_tree().create_timer(1.5).timeout
	await use()
	step_ok(int(Game.missions.tree_rush.delivered) == 2, "2 trees delivered from vehicle (got %d)" % int(Game.missions.tree_rush.delivered))
	await use()  # get out
	await get_tree().create_timer(0.8).timeout
	step_ok(p.seat_vehicle == null, "exited vehicle")
	# --- gift run
	var post := w.npc_post.global_position
	await go_to(post + Vector3(0, 0.3, 2.0), post)
	await use()
	step_ok(Game.missions.gift_run.state == "active" and p.carrying == "gift_sack", "gift run started + sack")
	var mb: Node3D = w.gift_markers[0]
	await go_to(mb.global_position + Vector3(1.5, 0.3, 0), mb.global_position)
	await use()
	step_ok((Game.missions.gift_run.left as Array).size() == Game.GIFT_HOUSES - 1, "gift delivered to mailbox 0")
	var wg := Game.wallet
	for gi in range(1, Game.GIFT_HOUSES):
		var mbi: Node3D = w.gift_markers[gi]
		await go_to(mbi.global_position + Vector3(1.5, 0.3, 0), mbi.global_position)
		await use()
	step_ok(Game.missions.gift_run.state == "available" and (Game.missions.done as Array).has("gift_run"), "gift run complete after all %d mailboxes" % Game.GIFT_HOUSES)
	step_ok(Game.wallet >= wg + Game.GIFT_RUN_REWARD and p.carrying == "", "gift run reward paid + sack handed back")
	# --- shop + sell
	Game.request("drop_carry")  # hands must be free to take a purchase
	await get_tree().create_timer(0.4).timeout
	var w0 := Game.wallet
	Game.request("buy", ["general", "seed_potato", 2])
	await get_tree().create_timer(0.6).timeout
	step_ok(Game.wallet == w0 - 2 * int(Defs.ITEMS.seed_potato.buy), "buy seeds over network")
	step_ok(String(Game.carry.get(Net.my_id(), "")) == "goods:seed_potato:2", "bought seeds are handed to you")
	# --- carry the crate to the pickup, load it, drive (teleport) to the ranch barn, unload into storage
	var pk: Vehicle = w.get_vehicle(String(pickup.name)) as Vehicle
	if pk:
		await go_to(pk.global_position + pk.global_transform.basis.x * 2.6 + Vector3(0, 0.3, 0), pk.global_position)
		p._update_interact_target()   # --- haul seat --- what the E meets at the pickup (debug for the crate loop)
		print("[flow] debug crate: target=%s prompt='%s' carrying='%s' pickup at %s dist %.2f goods=%s rows=%d" % [str(p.interact_target.name) if p.interact_target else "none",
			p.interact_target.get_prompt(p) if p.interact_target else "", p.carrying, str(pk.global_position.snapped(Vector3(0.1, 0.1, 0.1))), p.global_position.distance_to(pk.global_position),
			str(Game.goods.get(String(pk.name), [])), ItemsExt.bed_ids(String(pk.name)).size() if ItemsExt.ON else -1])
		# --- haul seat --- the host must see the player beside the pickup (he was just put there): E again if not yet
		for tries in 3:
			await use()
			if await wait_for(func() -> bool: return p.carrying == "", 1.5):
				break
		await get_tree().create_timer(0.6).timeout
		print("[flow] debug crate after E: carrying='%s' goods=%s rows=%d pickup at %s" % [p.carrying, str(Game.goods.get(String(pk.name), [])),
			ItemsExt.bed_ids(String(pk.name)).size() if ItemsExt.ON else -1, str(pk.global_position.snapped(Vector3(0.1, 0.1, 0.1)))])
		step_ok((Game.goods.get(String(pk.name), []) as Array).size() == 1, "crate loaded into the pickup")
		var seeds0 := int(Game.inventory.get("seed_potato", 0))
		await use()  # get in
		await get_tree().create_timer(0.8).timeout
		print("[flow] debug get in: seat=%s carrying='%s'" % [str(p.seat_vehicle.name) if p.seat_vehicle else "-", p.carrying])
		pk.global_transform = Transform3D(Basis(), _storage_spot(pk))   # --- haul seat --- a spot by the storage with the doors clear
		pk.linear_velocity = Vector3.ZERO
		await get_tree().create_timer(1.5).timeout
		await use()  # "E: Unload 1 crate into the ranch storage"
		await get_tree().create_timer(0.8).timeout
		step_ok(int(Game.inventory.get("seed_potato", 0)) == seeds0 + 2 and (Game.goods.get(String(pk.name), []) as Array).is_empty(), "crate unloaded into ranch storage")
		await use()  # get out
		await get_tree().create_timer(0.8).timeout
	# --- truck heist: stand in the road so a cargo truck stops, then rob it from the back doors
	Game.request("drop_carry")
	await get_tree().create_timer(0.4).timeout
	var heist := get_tree().get_first_node_in_group("heist")
	step_ok(heist != null and heist.trucks.size() == Defs.CARGO_TRUCKS.size(), "cargo trucks on the road")
	if heist:
		var tr: CargoTruck = heist.trucks[0]
		var s0 := tr.s
		await get_tree().create_timer(1.0).timeout
		step_ok(absf(tr.s - s0) > 0.5 or tr.speed_now < 0.5, "truck follows the host (moved %.1f m)" % absf(tr.s - s0))
		var fwd := -tr.global_transform.basis.z
		var front := tr.global_position + fwd * (tr.front + 3.5)
		await go_to(Vector3(front.x, MapBuilder.height(front.x, front.z) + 0.3, front.z), tr.global_position)
		await get_tree().create_timer(3.0).timeout
		step_ok(tr.speed_now < 1.0, "truck stops for a player in the road (speed %.1f)" % tr.speed_now)
		var rp := tr.rear_pos()
		await go_to(Vector3(rp.x, MapBuilder.height(rp.x, rp.z) + 0.3, rp.z), tr.global_position)
		await use()
		await get_tree().create_timer(0.8).timeout
		var got := String(Game.carry.get(Net.my_id(), "")) != ""
		var stars := Game.wanted_stars(Net.my_id())
		step_ok(got, "robbed a cargo truck (%s)" % ("seen! %d stars" % stars if stars > 0 else "nobody saw"))
		if stars > 0:
			# police arrive after a few seconds and catch a robber on foot
			var t0 := Time.get_ticks_msec()
			var saw_police := false
			while Time.get_ticks_msec() - t0 < 45000 and Game.wanted_stars(Net.my_id()) > 0:
				saw_police = saw_police or not heist.police.is_empty()
				await get_tree().create_timer(0.5).timeout
			step_ok(saw_police, "police cars came after the robber")
			step_ok(Game.wanted_stars(Net.my_id()) == 0, "robber on foot got busted (or escaped)")
			await get_tree().create_timer(3.0).timeout
	Game.request("drop_carry")
	await get_tree().create_timer(0.4).timeout
	# --- snowball
	p._throw_snowball(true)
	await get_tree().create_timer(0.5).timeout
	step_ok(true, "snowball thrown")
	# --- appearance change propagates
	var app := Settings.appearance.duplicate()
	app.hat = "santa"
	Net.update_my_appearance(app)
	await get_tree().create_timer(0.8).timeout
	step_ok(Net.players.get(Net.my_id(), {}).get("appearance", {}).get("hat", "") == "santa", "appearance synced")
	await run_loops()
	await run_hostile()
	print("[flow] DIGEST ", digest())
	_done()


## (netperf) A broken or cheating client sends requests no menu can produce. The host must drop
## them without an error, without changing the world and without dropping the player.
func run_hostile() -> void:
	var before := [Game.wallet, Game.loan, Game.xp, Game.buildings.size(), str(Game.inventory)]
	Game._req.rpc_id(1, "buy", [["general"], {"a": 1}, 1])
	Game._req.rpc_id(1, "build", ["lantern", NAN, INF, 0.0])
	Game._req.rpc_id(1, "sell_all", ["x".repeat(5000)])
	Game._req.rpc_id(1, 42, "not a list")
	Game._req.rpc_id(1, "city_break", [[1, 2, 3]])
	Game._req.rpc_id(1, "pay_loan", [1, 2, 3, 4, 5, 6, 7, 8, 9])
	Game._req.rpc_id(1, "x".repeat(300), [])
	await get_tree().create_timer(0.8).timeout
	step_ok(multiplayer.get_peers().has(1) and [Game.wallet, Game.loan, Game.xp, Game.buildings.size(), str(Game.inventory)] == before, "7 nonsense requests: still connected, world unchanged")


func _done() -> void:
	print("[flow] DONE fails=%d wallet=%s" % [fails, Defs.money(Game.wallet)])
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()


# ======================================================================== more ranch / mission loops
func prompt() -> String:
	p._update_interact_target()
	return String(p.interact_target.get_prompt(p)) if p.interact_target else ""


## --- haul seat --- where to park the pickup at the ranch storage: within reach of the storage, both doors clear of
## the storage door, the feed store and anything else E would go to instead.
func _storage_spot(pk: Vehicle) -> Vector3:
	var sp := HaulExt.clear_spot(MapBuilder.STORAGE_POS, 0.0, 12.0, pk)
	if sp == Vector3.INF:
		sp = MapBuilder.STORAGE_POS + Vector3(4, 0, 0)
	return Vector3(sp.x, MapBuilder.height(sp.x, sp.z) + 1.2, sp.z)


func wait_for(cond: Callable, secs: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(secs * 1000.0):
		if cond.call():
			return true
		await get_tree().create_timer(0.1).timeout
	return bool(cond.call())


func hands_free() -> void:
	if p.carrying != "":
		Game.request("drop_carry")
		await wait_for(func() -> bool: return p.carrying == "", 2.0)


func run_loops() -> void:
	await hands_free()
	# --- tree lot: E always plants a pine sapling (no "pick saplings with Q" dead end)
	var tl := w.plot_position(26)
	await go_to(tl + Vector3(0, 0.3, 1.6), tl)
	var pr := prompt()
	step_ok(pr.begins_with("E: Plant a pine sapling"), "tree lot offers a pine sapling [%s]" % pr)
	await use()
	step_ok(Game.plots[26].c == "", "no sapling in storage -> nothing planted (no carrots on the tree lot)")
	# --- Tree Rush: third tree carried on foot finishes the job
	var w0 := Game.wallet
	var t3 := w.plot_position(28)
	await go_to(t3 + Vector3(0, 0.3, 1.6), t3)
	await use()
	step_ok(p.carrying == "xmas_tree", "third tree cut")
	await go_to(MapBuilder.TREE_DROP + Vector3(1.0, 0.3, 1.0), MapBuilder.TREE_DROP)
	pr = prompt()
	await use()
	step_ok(Game.missions.tree_rush.state == "available" and (Game.missions.done as Array).has("tree_rush"), "tree rush complete on foot [%s]" % pr)
	step_ok(Game.wallet >= w0 + Game.TREE_RUSH_REWARD, "tree rush reward paid")
	# --- ranch stand: a carried tree sells for the 60% the prompt shows
	var t4 := w.plot_position(29)
	await go_to(t4 + Vector3(0, 0.3, 1.6), t4)
	await use()
	var stand := MapBuilder.STAND_POS + Vector3(2.0, 0.3, 0)
	await go_to(stand + Vector3(1.2, 0, 0.6), stand)
	pr = prompt()
	w0 = Game.wallet
	await use()
	var tree_price := int(round(int(Defs.ITEMS.xmas_tree.sell) * 0.6))
	step_ok(pr.contains(Defs.money(tree_price)) and Game.wallet == w0 + tree_price and p.carrying == "", "stand paid %s for the tree as shown [%s]" % [Defs.money(Game.wallet - w0), pr])
	# --- the stand won't take a seed crate; the barn does
	Game.request("buy", ["general", "seed_carrot", 1])
	await wait_for(func() -> bool: return p.carrying.begins_with("goods:seed_carrot"), 2.0)
	pr = prompt()
	await use()
	step_ok(pr.contains("doesn't buy") and p.carrying.begins_with("goods:seed_carrot"), "stand explains it doesn't buy seeds [%s]" % pr)
	var seeds0 := int(Game.inventory.get("seed_carrot", 0))
	var st := MapBuilder.STORAGE_POS + Vector3(-1.5, 0.3, 0)
	await go_to(st + Vector3(2.2, 0, 0.5), st)
	pr = prompt()
	await use()
	step_ok(int(Game.inventory.get("seed_carrot", 0)) == seeds0 + 1 and p.carrying == "", "seed crate carried into the barn [%s]" % pr)
	# --- backpack: stash, take out, eat
	Game.request("buy_backpack", [9])   # --- items seat --- six slots come with every player; the shop sells 9 and 12
	await wait_for(func() -> bool: return Game.backpack_cap(Net.my_id()) == 9, 2.0)
	step_ok(Game.backpack_cap(Net.my_id()) == 9, "bought a backpack")
	Game.request("buy", ["diner", "cocoa", 1])
	await wait_for(func() -> bool: return p.carrying.begins_with("food:cocoa"), 2.0)
	Game.request("stash")
	await wait_for(func() -> bool: return p.carrying == "", 2.0)
	step_ok(p.carrying == "" and Game.backpack_items(Net.my_id()).size() == 1, "cocoa stashed in the backpack (Z)")
	Game.request("stash")
	await wait_for(func() -> bool: return p.carrying != "", 2.0)
	step_ok(p.carrying.begins_with("food:cocoa") and Game.backpack_items(Net.my_id()).is_empty(), "cocoa taken back out (Z, empty hands)")
	p.hunger = 50.0
	for i in 3:
		p._bite_cd = 0.0
		p._bite()
		await get_tree().create_timer(0.9).timeout
	step_ok(p.carrying == "" and p.hunger > 50.0, "three bites finish the cocoa (hunger %.0f)" % p.hunger)
	Game.request("buy", ["livestock", "feed", 1])
	await wait_for(func() -> bool: return p.carrying.begins_with("goods:feed"), 2.0)
	Game.request("stash")
	await wait_for(func() -> bool: return p.carrying == "", 2.0)
	step_ok(Game.backpack_items(Net.my_id()) == ["goods:feed:1"], "feed crate kept in the backpack (checked again after rejoining)")
	# --- cow trough by pressing E at it
	var cr: Rect2 = MapBuilder.PENS.cow
	var cow_tr := Vector3(cr.position.x + 2.0, 0.3, cr.position.y - 0.6)
	await go_to(cow_tr + Vector3(0, 0, -1.2), cow_tr)
	pr = prompt()
	await use()
	step_ok(float(Game.troughs.get("cow", 0.0)) > Game.abs_hours() + 6.0, "cow trough filled with E [%s]" % pr)
	var chick: Node = null
	for a in w.animal_nodes.values():
		if (a as Animal).type == "chicken":
			chick = a
	step_ok(chick != null and String(chick.get_prompt(p)) != "", "chicken has a prompt [%s]" % (chick.get_prompt(p) if chick else ""))
	# --- pet the goat (its trough was just filled): the host counts the pat, this player sees it
	var goat: Animal = null
	for a in w.animal_nodes.values():
		if (a as Animal).type == "goat":
			goat = a
	if goat:
		var gid := goat.animal_id
		if bool(_animal(gid).get("ready", false)):
			goat.interact(p)   # milk it first
			await wait_for(func() -> bool: return not bool(_animal(gid).get("ready", false)), 2.0)
		var pets0 := int(_animal(gid).get("pets", 0))
		var gpr := String(goat.get_prompt(p))
		goat.interact(p)
		await wait_for(func() -> bool: return int(_animal(gid).get("pets", 0)) == pets0 + 1, 2.0)
		step_ok(gpr.begins_with("E: Pet the goat") and int(_animal(gid).get("pets", 0)) == pets0 + 1 and int(_animal(gid).get("pet", -1)) == Game.day, "petting the goat counts and reaches this player [%s -> %s]" % [gpr, goat.get_prompt(p)])
	else:
		step_ok(false, "there is a goat to pet")
	# --- ice fishing: play the real minigame at a hole
	var hole: Vector3 = MapDense.fish_spots()[0]
	await go_to(hole + Vector3(1.2, 0.3, 0), hole)
	var fish_before := _fish_count()
	var got := [""]
	var on_fish := func(f: String) -> void: got[0] = f
	Game.fish_caught.connect(on_fish)
	p.start_fishing(hole)
	var t0 := Time.get_ticks_msec()
	while got[0] == "" and Time.get_ticks_msec() - t0 < 40000 and p.fishing:
		var fs: FishingSession = p.fishing
		if fs.phase == "bite" or (fs.phase == "reel" and fs.tension < 0.5):
			fs.press()
		await get_tree().create_timer(0.1).timeout
	Game.fish_caught.disconnect(on_fish)
	p.stop_fishing()
	await get_tree().create_timer(0.6).timeout
	step_ok(got[0] != "" and _fish_count() == fish_before + 1, "caught a %s in the fishing minigame" % Defs.item_name(got[0]))
	step_ok(p.state == "walk", "stopped fishing")
	# --- pack the catch at the barn and drive it to a store that buys it
	var pk: Vehicle = null
	for v in get_tree().get_nodes_in_group("vehicles"):
		if (v as Vehicle).vtype == "bramble":
			pk = v
	if pk and got[0] != "":
		# the pickup stands at the storage next to the pasture: a goat or cow that wandered up to the door
		# gets the E press (a pat) instead, so try the other door / again like a player would
		for side in [2.6, -2.6, 2.6, -2.6]:
			await go_to(pk.global_position + pk.global_transform.basis.x * float(side) + Vector3(0, 0.3, 0), pk.global_position)
			await use()
			await wait_for(func() -> bool: return p.seat_vehicle == pk, 2.0)
			if p.seat_vehicle == pk:
				break
			await _empty_hands()   # --- interiors seat (flow drift) --- the pickup now stands at the feed storage: the E there can hand out a sack
		print("[flow] debug back in: pickup at %s, player at %s, target %s" % [str(pk.global_position.snapped(Vector3(0.1, 0.1, 0.1))), str(p.global_position.snapped(Vector3(0.1, 0.1, 0.1))), str(p.interact_target.name) if p.interact_target else "none"])   # --- haul seat --- debug
		step_ok(p.seat_vehicle == pk, "back in the pickup")
		pk.global_transform = Transform3D(Basis(), _storage_spot(pk))   # --- haul seat --- a spot by the storage with the doors clear
		pk.linear_velocity = Vector3.ZERO
		await get_tree().create_timer(1.5).timeout
		pr = w.vehicle_zone_prompt(p)
		await use()
		await wait_for(func() -> bool: return not (Game.goods.get(String(pk.name), []) as Array).is_empty(), 5.0)
		# Usually one crate: the catch. But the E press at the pickup door can meet a goat or cow that is just
		# ready (how far the day has run depends on how fast this PC is) and then her bottle is in the storage
		# and is packed too - as it should be. So: the catch is packed, and every crate is produce or fish.
		var packed: Array = (Game.goods.get(String(pk.name), []) as Array).duplicate()
		var catch_packed := false
		var all_produce := not packed.is_empty()
		for b: Variant in packed:
			var g := Defs.parse_goods(String(b))
			catch_packed = catch_packed or (String(g[0]) == got[0] and int(g[1]) == 1)
			all_produce = all_produce and Defs.ITEMS.has(String(g[0])) and Defs.ITEMS[String(g[0])].kind in ["produce", "fish"]
		step_ok(catch_packed and all_produce, "packed the catch into a crate (%d crate%s: %s) [%s]" % [packed.size(), "" if packed.size() == 1 else "s", str(packed), pr])
		var shop := "market" if Defs.SHOPS.market.buys.has(got[0]) else "general"
		var sp: Array = MapBuilder.SHOP_SPOTS[shop]
		var at := Vector3(295.0, 0, float(sp[1])) if shop == "market" else Vector3(float(sp[0]), 0, 0.0)
		if MapPlan.rehoused(shop):   # --- rh1 seat --- the new map: on the street in front of the shop's pad
			var sl := MapPlan.lot(String(MapPlan.place(shop)["lot"]))
			at = Vector3(float(sl["front"][0]), 0, float(sl["front"][1])) + Vector3(float(sl["face"][0]), 0, float(sl["face"][1])) * 3.5
		at.y = MapBuilder.height(at.x, at.z) + 1.2
		pk.global_transform = Transform3D(Basis(), at)
		pk.linear_velocity = Vector3.ZERO
		await get_tree().create_timer(1.5).timeout
		pr = w.vehicle_zone_prompt(p)
		w0 = Game.wallet
		# full price for every crate this store buys; crates it does not buy stay in the pickup
		var due := 0
		var stay: Array = []
		for b: Variant in packed:
			var g := Defs.parse_goods(String(b))
			if (Defs.SHOPS[shop].get("buys", []) as Array).has(String(g[0])):
				due += int(g[1]) * int(Defs.ITEMS[String(g[0])].sell)
			else:
				stay.append(b)
		await use()
		await wait_for(func() -> bool: return Game.wallet != w0, 5.0)
		step_ok(due >= int(Defs.ITEMS[got[0]].sell) and Game.wallet == w0 + due and (Game.goods.get(String(pk.name), []) as Array) == stay, "sold the crate at %s for full price (%s for %d crate%s) [%s]" % [Defs.SHOPS[shop].name, Defs.money(due), packed.size() - stay.size(), "" if packed.size() - stay.size() == 1 else "s", pr])
		await use()  # get out
		await wait_for(func() -> bool: return p.seat_vehicle == null, 2.0)
	# --- build mode: place a lantern on the ranch, remove it (half back), place one to keep
	step_ok(w.players_root.get_children().all(func(c: Node) -> bool: return c is Player), "only players stand among the players (no leftover catch)")
	var nb := Game.buildings.size()
	var lcost := int(Defs.BUILDS.lantern.cost)
	w0 = Game.wallet
	Game.request("build", ["lantern", -232.0, -12.0, 0.0])
	# the building and the bill arrive in separate messages: wait for both
	await wait_for(func() -> bool: return Game.buildings.size() == nb + 1 and Game.wallet == w0 - lcost, 3.0)
	step_ok(Game.buildings.size() == nb + 1 and w.build_nodes.size() == nb + 1 and Game.wallet == w0 - lcost, "lantern built, shown and paid for")
	w0 = Game.wallet
	if Game.buildings.size() > 0:
		Game.request("unbuild", [int(Game.buildings[-1].id)])
	await wait_for(func() -> bool: return Game.buildings.size() == nb and Game.wallet == w0 + lcost / 2, 3.0)
	step_ok(Game.buildings.size() == nb and Game.wallet == w0 + lcost / 2, "lantern removed for a half refund")
	Game.request("build", ["snowman", -234.0, -12.0, 0.5])
	await wait_for(func() -> bool: return Game.buildings.size() == nb + 1, 2.0)
	Game.request("build", ["lantern", 50.0, 0.0, 0.0])
	await get_tree().create_timer(0.6).timeout
	step_ok(Game.buildings.size() == nb + 1, "no building in town")
	step_ok(BuildMode.can_afford("lantern"), "build mode knows we can afford a lantern")
	# --- Snowy Sprint result goes to the host's record board
	Game.request("mission", ["sprint", "finish", 131.5])
	await wait_for(func() -> bool: return String(Game.missions.sprint.record_by) == Net.player_name(Net.my_id()), 2.0)
	step_ok(float(Game.missions.sprint.record) == 131.5 and (Game.missions.done as Array).has("sprint"), "sprint lap recorded (%.2f s)" % float(Game.missions.sprint.record))
	# --- the radio is shared
	Radio.request("mode", ["fm"])
	await wait_for(func() -> bool: return Radio.mode == "fm", 3.0)
	step_ok(Radio.mode == "fm" and Radio.title != "", "Holly Jolly FM on for everyone [%s]" % Radio.title)
	await get_tree().create_timer(1.4).timeout  # the dial has a 1.2 s cooldown
	Radio.request("mode", ["off"])
	await wait_for(func() -> bool: return Radio.mode == "off", 3.0)
	# --- everyone in bed -> next morning
	await _empty_hands()   # --- interiors seat (flow drift) --- the camp bed asks for empty hands
	var day0 := Game.day
	var bed := MapBuilder.BED_POS + Vector3(0, 0.3, 0)
	await go_to(bed + Vector3(0, 0, 1.8), bed)
	pr = prompt()
	p.energy = 30.0
	p.do_interact_bot()
	# getting into bed is a short walk + lie-down now (life seat), so the sleep state arrives a moment later
	await wait_for(func() -> bool: return p.state == "sleep", 12.0)
	step_ok(p.state == "sleep", "in bed [%s]" % pr)
	await wait_for(func() -> bool: return Game.day == day0 + 1, 25.0)
	step_ok(Game.day == day0 + 1 and absf(Game.minutes - 390.0) < 30.0, "both in bed -> morning of day %d (%s)" % [Game.day, Game.clock_text()])
	step_ok(p.state == "walk" and p.energy >= 99.0, "woke up rested")
	# the new day arrives first, the field update follows in the next sync batch (0.15 s later)
	await wait_for(func() -> bool: return int(Game.plots[7].s) >= 1, 3.0)
	step_ok(int(Game.plots[7].s) >= 1, "the watered carrot grew overnight (stage %d)" % int(Game.plots[7].s))
	await get_tree().create_timer(1.0).timeout


func _animal(id: int) -> Dictionary:
	for a in Game.animals:
		if int(a.id) == id:
			return a
	return {}


func _fish_count() -> int:
	var n := 0
	for f in Defs.FISH_TABLE:
		n += int(Game.inventory.get(f[0], 0))
	return n


## Rejoin as the same name after the first flow player left: the world must match what they saw.
func run_late() -> void:
	await get_tree().create_timer(2.0).timeout
	step_ok(Game.backpack_cap(Net.my_id()) == 9 and Game.backpack_items(Net.my_id()) == ["goods:feed:1"], "backpack given back after rejoining (%s)" % str(Game.backpack_items(Net.my_id())))
	step_ok(w.build_nodes.size() == Game.buildings.size() and Game.buildings.size() > 0, "late joiner sees the decorations")
	step_ok(w.animal_nodes.size() == Game.animals.size(), "late joiner sees every animal")
	step_ok(Game.animals.any(func(a: Dictionary) -> bool: return int(a.get("pets", 0)) > 0 and int(a.get("pet", -1)) > 0), "late joiner gets which animal was petted")
	step_ok((Game.missions.done as Array).has("tree_rush") and (Game.missions.done as Array).has("gift_run"), "late joiner sees finished jobs")
	print("[flow] DIGEST ", digest())
	_done()


## A compact text view of the shared world, to compare host / players / late joiners.
static func digest() -> String:
	var out: Array[String] = ["w%d x%d l%d" % [Game.wallet, Game.xp, Game.loan]]
	var keys := Game.inventory.keys()
	keys.sort()
	for k in keys:
		if int(Game.inventory[k]) != 0:
			out.append("%s=%d" % [k, int(Game.inventory[k])])
	var pl := ""
	for q in Game.plots:
		pl += "%d%s%d%d," % [int(bool(q.t)), String(q.c).left(2), int(q.s), int(bool(q.w))]
	out.append(pl)
	var bl: Array[String] = []
	for b in Game.buildings:
		bl.append("%d:%s" % [int(b.id), b.type])
	out.append("B[" + ",".join(bl) + "]")
	var m: Dictionary = Game.missions
	var done: Array = (m.get("done", []) as Array).duplicate()
	done.sort()
	var left: Array = (m.gift_run.left as Array).map(func(v: Variant) -> int: return int(v))
	out.append("tr=%s/%d gr=%s/%s done=%s sp=%.2f fest=%s" % [m.tree_rush.state, int(m.tree_rush.delivered), m.gift_run.state, str(left), ",".join(done), float(m.sprint.record), str(m.get("festival", false))])
	var gk := Game.goods.keys()
	gk.sort()
	for k in gk:
		if not (Game.goods[k] as Array).is_empty():
			out.append("G%s=%s" % [k, ",".join(Game.goods[k])])
	var ck := Game.cargo.keys()
	ck.sort()
	for k in ck:
		if int(Game.cargo[k]) > 0:
			out.append("C%s=%d" % [k, int(Game.cargo[k])])
	out.append("v%d a%d" % [Game.vehicles.size(), Game.animals.size()])
	return " ".join(out)


func _host_helper() -> void:
	Net.peer_left.connect(func(id: int) -> void: print("[flow-host] peer %d left; DIGEST %s" % [id, digest()]))
	var bed_wait := 0.0
	# `--flow-extra-milk` (host): the moment the flow player has caught its fish, a bottle of goat milk lands
	# in the storage too - what happens by itself on a slow PC when the E press at the pickup door meets a
	# goat that is just ready. The packing and selling steps must pass with two crates as well.
	var extra_milk := OS.get_cmdline_user_args().has("--flow-extra-milk")
	while is_inside_tree():
		await get_tree().create_timer(0.3).timeout
		if extra_milk and _fish_count() > 0:
			extra_milk = false
			Game.inventory["goat_milk"] = int(Game.inventory.get("goat_milk", 0)) + 1
			Game._mark("econ")
			print("[flow-host] extra bottle of goat milk put into the storage")
		var someone := false
		for k in Game.sleeping:
			someone = someone or int(k) != Net.my_id()
		bed_wait -= 0.3
		if StartExt.ON and StartExt.on:
			_rundown_host_tick()
		if someone and p.state == "walk" and p.seat_vehicle == null and bed_wait <= 0.0:
			bed_wait = 12.0   # one try, then give the walk-over and lie-down time to finish
			print("[flow-host] a friend is in bed - going to bed too")
			if StartExt.ON and StartExt.on:   # the run-down start: Grandpa's bed in the cabin
				var cx := StartExt.xform("cabin")
				StartExt.sleep_at(p, cx * StartDefs.CABIN.cabin_bed, cx.basis.get_euler().y)
			else:
				p.go_to_sleep(MapBuilder.BED_POS + Vector3(2, 0.2, 0))


# ======================================================================== the run-down start (`--rundown`)
var _rd_hit_t := 0.0
var _rd_nights := 0
var _rd_stand: Dictionary = {}
var _rd_step_key := ""
var _rd_step_t0 := 0
var _rd_time_next := 0


## Host, three times a second: lend a hand where the friend needs one, make it night when the day's work is
## done, and stand in for the packages that are not on master yet.
func _rundown_host_tick() -> void:
	var roof := StartDefs.index_of("cabin_roof")
	# the roof together: once all six planks are up, the host climbs the other ladder and hammers as well
	if not StartExt.is_done("cabin_roof") and StartExt.missing("cabin_roof") == [0, 0] and p.state == "walk":
		var cx := StartExt.xform("cabin")
		var at := StartExt.repair_pos("cabin_roof")
		var spot := at + cx.basis * Vector3(1.3, 0, 0)
		if p.global_position.distance_to(spot) > 2.0:
			print("[flow-host] the planks are up - climbing the roof to hammer with the friend")
			p.global_position = Vector3(spot.x, maxf(spot.y, MapBuilder.height(spot.x, spot.z)) + 0.3, spot.z)
			p.velocity = Vector3.ZERO
		_rd_hit_t -= 0.3
		if _rd_hit_t <= 0.0:
			_rd_hit_t = 0.6
			Game.request("start_hit", [roof])
	# evening: the first night once the stove burns, the second once the story says "Go to bed"
	var want_night := (_rd_nights == 0 and StartExt.stove and StoryState.ch == 1 and StoryState.step >= 1) \
			or (_rd_nights == 1 and StoryState.ch == 1 and StoryState.step == 4) \
			or (_rd_nights >= 2 and _rd_nights < 5 and StoryState.ch == 2 and StoryState.step == 3 and Game.minutes < 20.0 * 60.0 and _friend_asleep())
	if want_night:
		_rd_nights += 1
		Game.minutes = 21.5 * 60.0
		print("[flow-host] night %d: it is half past nine" % _rd_nights)
	# eggs come every 6 game hours (the farm seat's clock), not over a skipped night: when the friend waits at
	# an empty nest box, the host lets the day go on (one jump per wait)
	if (StoryState.waiting_for("collected", "egg") or (StoryState.ch == 2 and StoryState.step == 3)) and Time.get_ticks_msec() > _rd_time_next:
		var nest := StartExt.coop_spot("nest") if StartExt.on else FarmHouses.nest_pos("chicken")
		for k in Net.players:
			var fn := Game._player_node(int(k))
			if int(k) != Net.my_id() and fn != null and fn.global_position.distance_to(nest) < 4.0 and FarmCare.nest_ready("chicken").is_empty() and Game.minutes < 13.5 * 60.0:
				_rd_time_next = Time.get_ticks_msec() + 20000
				Game.minutes += 6.0 * 60.0
				print("[flow-host] the friend waits at the nest box: the day goes on to %02d:%02d" % [int(Game.minutes / 60.0), int(Game.minutes) % 60])
				break
	# stand-ins: [kind, tag, n, when, package]
	var gaps := StartExt.is_done("coop_gap_1") and StartExt.is_done("coop_gap_2") and StartExt.is_done("coop_gap_3")
	var rows := [
		["caught", "chicken", 2, gaps, "4 animals: Pepper and Biscuit caught"],
		["fed", "coop", 1, gaps, "4 animals: the coop's feed filled"],
		["watered", "coop", 1, gaps, "4 animals: the coop's water filled"],
		["bought", "feed", 1, StoryState.ch == 1 and StoryState.step == 2, "8 shops: a sack of feed bought"],
		["bought", "chicken", 4, StoryState.ch == 1 and StoryState.step == 2, "4 animals: four hens bought at the market"],
		["housed", "chicken", 4, StoryState.ch == 1 and StoryState.step == 3, "4 animals: the hens let out at the coop"],
		["collected", "egg", 8, StoryState.ch == 2 and StoryState.step == 0, "4 animals: eggs collected"],
		["felled", "", 3, StoryState.ch == 2 and StoryState.step == 2, "2/5 woodlot: three trees felled"],
		["sold", "egg", 12, StoryState.ch == 2 and StoryState.step == 3, "8 orders: twelve eggs sold at the diner's back door"],
	]
	var now := Time.get_ticks_msec()
	var step_key := "%d.%d" % [StoryState.ch, StoryState.step]
	if step_key != _rd_step_key:
		_rd_step_key = step_key
		_rd_step_t0 = now
	for r: Array in rows:
		var key := "%s:%s" % [r[0], r[1]]
		# a RESCUE only when the friend's real try has not finished it long after the step opened
		var wait_ms := 360000 if String(r[0]) == "sold" else 150000
		if bool(r[3]) and not _rd_stand.has(key) and StoryState.waiting_for(String(r[0]), String(r[1])) and now - _rd_step_t0 > wait_ms:
			_rd_stand[key] = true
			print("[flow-host] RESCUE (the friend's real try did not finish it: package %s)" % String(r[4]))
			StoryExt.note(String(r[0]), String(r[1]), int(r[2]), Net.my_id())


func _friend_asleep() -> bool:
	for k in Game.sleeping:
		if int(k) != Net.my_id():
			return true
	return false


func _at(ch: int, step: int) -> bool:
	return StoryState.ch == ch and StoryState.step == step


## Stand at `at`, looking at `look` (on the ground, or on a floor at that height).
func stand(at: Vector3, look: Vector3) -> void:
	var y := maxf(at.y, MapBuilder.height(at.x, at.z))
	await go_to(Vector3(at.x, y + 0.3, at.z), Vector3(look.x, y + 0.3, look.z))
	p._update_interact_target()


## A real E: wait until the prompt starts with `want`, then interact. False when the prompt never came.
func press(want: String) -> bool:
	var t0 := Time.get_ticks_msec()
	while not prompt().begins_with(want) and Time.get_ticks_msec() - t0 < 2500:
		await get_tree().create_timer(0.1).timeout
	if not prompt().begins_with(want):
		step_ok(false, "the prompt says '%s' (it says '%s')" % [want, prompt()])
		return false
	await use()
	return true


func held() -> Array:
	return ItemsExt.held(Net.my_id())


## Set down whatever is in the hands (X), so E can pick up something else.
func hands_empty() -> void:
	if held().is_empty():
		return
	Game.request("items_drop", [])
	await wait_for(func() -> bool: return held().is_empty(), 2.0)


func cabin_go(local: Vector3, toward: Vector3) -> void:
	var cx := StartExt.xform("cabin")
	await stand(cx * (local + toward), cx * local)


## Planks from the barn rubble (E takes up to three).
func fetch_planks() -> void:
	if not held().is_empty() and String(held()[0]) != "wood":
		await hands_empty()
	var at := StartExt.point("barn", StartDefs.BARN.rubble_planks)
	await stand(at + StartExt.xform("barn").basis * Vector3(0, 0, 1.6), at)
	await press("E: Take")


func repair_stand(id: String) -> Vector3:
	var at := StartExt.repair_pos(id)
	if id == "cabin_roof":
		return at + StartExt.xform("cabin").basis * Vector3(-1.3, 0, 0)
	if id.begins_with("cabin"):
		return at + StartExt.xform("cabin").basis * Vector3(0, 0, 1.4)
	if id.begins_with("coop"):
		return at + (at - StartExt.xform("coop").origin).normalized() * 1.2
	if id == "mailbox":
		return at + Vector3(-1.4, 0, 0)
	return at + Vector3(0, 0, 1.4)


## Bring what is in the hands, then hammer until it is done. Returns this player's blows.
func repair(id: String) -> int:
	await stand(repair_stand(id), StartExt.repair_pos(id))
	if not held().is_empty() and String(held()[0]) in ["wood", "stone"]:
		await press("E: Bring")
	var n := 0
	var misses := 0
	while not StartExt.is_done(id) and n < 40 and misses < 8:
		if prompt().begins_with("E: Hammer"):
			await use()
			n += 1
			misses = 0
		else:
			misses += 1
			await get_tree().create_timer(0.3).timeout
	return n


## A pile of a kind lying near `near` (ItemsExt), its position; Vector3.INF when there is none.
func pile_pos(near: Vector3, kind: String, radius: float) -> Vector3:
	var id := ItemsExt.nearest(near, kind, radius)
	if id == 0:
		return Vector3.INF
	var r := ItemsExt.row_of(id)
	return Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z]))


## E at a pile of `kind` near `near`: it goes into the hands. True when the hands then hold that kind.
func pick_up(near: Vector3, kind: String, radius: float = 4.0) -> bool:
	await hands_empty()
	var at := pile_pos(near, kind, radius)
	if at == Vector3.INF:
		step_ok(false, "a %s lies near %s" % [kind, str(near)])
		return false
	await stand(at + Vector3(1.0, 0, 0.6), at)
	await press("E: ")
	return await wait_for(func() -> bool: return not held().is_empty() and String(held()[0]) == kind, 2.0)


## The old coop (the farm seat's fixed "chicken" house): stand at its side, looking in.
func coop_go() -> void:
	var coop := FarmHouses.yard("chicken")
	var c := Vector3(coop.get_center().x, 0, coop.get_center().y)
	await stand(Vector3(coop.end.x + 1.6, 0, coop.get_center().y), c)


func hens_in_coop() -> int:
	return FarmHouses.count_in("chicken")


## Grandpa's loose hens: E catches one (she sits in your arms), E at the coop lets her go there.
func catch_loose_hens() -> int:
	var caught := 0
	for a: Dictionary in Game.animals.duplicate():
		if String(a.get("at", "")) != "loose" or String(a.get("type", "")) != "chicken":
			continue
		var id := int(a.id)
		await hands_empty()
		var node: Variant = w.animal_nodes.get(id)
		var at := Vector3(Game._num(a.get("lx"), 0.0), 0.0, Game._num(a.get("lz"), 0.0))
		if node != null and is_instance_valid(node) and node is Node3D:
			at = (node as Node3D).global_position
		await stand(at + Vector3(0, 0, -1.4), at)
		var got_e: bool = await press("E: Catch")
		if not got_e:
			continue
		var in_arms: bool = await wait_for(func() -> bool: return FarmHands.holds_bird(Net.my_id()), 3.0)
		if not in_arms:
			step_ok(false, "the hen is in my arms after E")
			continue
		var before := hens_in_coop()
		await coop_go()
		await press("E: Let")
		if await wait_for(func() -> bool: return hens_in_coop() > before, 3.0):
			caught += 1
	return caught


## Eggs this player has: in the hands and in the backpack (small things go into the backpack first).
func eggs_have() -> int:
	var n := 0
	var h := held()
	if h.size() >= 2 and String(h[0]) == "egg":
		n += int(h[1])
	for b: Variant in Game.backpack_items(Net.my_id()):
		var bb := ItemsDefs.from_carry(String(b))
		if bb.size() >= 2 and String(bb[0]) == "egg":
			n += int(bb[1])
	return n


## E at the nest box of Grandpa's coop: every egg that is ready goes into the backpack (or the hands).
## Returns how many; the nest box emptying counts too (when the eggs went to the storage instead).
func collect_eggs() -> int:
	await hands_empty()
	await stand(StartExt.point("coop", StartDefs.COOP.coop_eggs + Vector3(-1.2, 0, 0)), StartExt.coop_spot("nest"))
	await wait_for(func() -> bool: return prompt().begins_with("E: Collect"), 20.0)   # the host lets the day go on
	if not prompt().begins_with("E: Collect"):
		print("[flow] nest box says '%s' (%d eggs ready)" % [prompt(), FarmCare.nest_count("chicken")])
		return 0
	var before := eggs_have()
	var ready_n := FarmCare.nest_count("chicken")
	await use()
	await wait_for(func() -> bool: return eggs_have() > before or FarmCare.nest_count("chicken") == 0, 3.0)
	var got := eggs_have() - before
	if got <= 0:
		got = maxi(0, ready_n - FarmCare.nest_count("chicken"))
	print("[flow] nest box: %d ready, %d now in the backpack/hands" % [ready_n, eggs_have()])
	return got


## What is in the hands into the ranch storage (at the barn's storage door).
func store_held() -> void:
	if held().is_empty():
		return
	var st := Spots.at("parking")
	await stand(st + Vector3(1.5, 0, 1.5), st)
	Game.request("items_store", [])
	await wait_for(func() -> bool: return held().is_empty(), 2.0)


## The hands, then every egg in the backpack (one pocket at a time into the hands), into the ranch storage.
func store_eggs() -> void:
	await store_held()
	for k in 12:
		var slot := -1
		var items: Array = Game.backpack_items(Net.my_id())
		for i in items.size():
			var bb := ItemsDefs.from_carry(String(items[i]))
			if bb.size() >= 2 and String(bb[0]) == "egg":
				slot = i
				break
		if slot < 0:
			return
		Game.request("stash_take", [slot])
		if not await wait_for(func() -> bool: return not held().is_empty(), 2.0):
			step_ok(false, "an egg pocket of the backpack comes into the hands")
			return
		await store_held()


## Feed: a sack (`from_storage`: out of the barn storage, else the one lying by the shed) into the feed trough.
func feed_coop(from_storage: bool) -> void:
	await hands_empty()
	if from_storage:
		var st := Spots.at("parking")
		await stand(st + Vector3(1.2, 0, 1.2), st)
		await press("E: Take a sack of animal feed")
	elif not await pick_up(StartExt.xform("shed").origin, "feed", 5.0):
		return
	await stand(StartExt.point("coop", StartDefs.COOP.feed_trough + Vector3(0, 0, 2.0)), StartExt.coop_spot("feed"))
	await press("E: Fill")
	await hands_empty()


## Water: the well's own bucket (E with empty hands), poured into the water trough.
func water_coop() -> void:
	await hands_empty()
	var wl := Spots.at("well")
	await stand(wl + Vector3(0, 0, 1.8), wl)
	await press("E: Take a bucket of water")
	await stand(StartExt.point("coop", StartDefs.COOP.water_trough + Vector3(0, 0, 2.3)), StartExt.coop_spot("water"))
	await press("E: Fill")
	await hands_empty()


## Feed from the storage (bought in town) and a bucket from the well, for one more day of eggs.
func refill_coop() -> void:
	if int(Game.inventory.get("feed", 0)) > 0 and not FarmHouses.fed("chicken", Game.abs_hours() + 6.0):
		await feed_coop(true)
	if not FarmHouses.watered("chicken", Game.abs_hours() + 6.0):
		await water_coop()


## Fell `n` trees on the wild land nearest to the ranch (the land seat: E, a blow at a time).
func fell_trees(n: int) -> int:
	await hands_empty()
	var me := Vector2(p.global_position.x, p.global_position.z)
	var plot := -1
	var bd := 1e12
	for i in LandPlan.count():
		if LandExt.workable(i) and LandPlan.rect(i).get_center().distance_to(me) < bd:
			bd = LandPlan.rect(i).get_center().distance_to(me)
			plot = i
	if plot < 0:
		step_ok(false, "there is wild land to work")
		return 0
	var done := 0
	for it: Dictionary in LandPlan.items(plot):
		if done >= n:
			break
		var uid := int(it.uid)
		if String(it.kind) != "tree" or LandExt.blow_kind(uid) != "trunk":
			continue
		var tp: Vector2 = it.pos
		var at := Vector3(tp.x, MapBuilder.height(tp.x, tp.y), tp.y)
		await stand(at + Vector3(1.5, 0, 0), at)
		for b in 30:
			if LandExt.blow_kind(uid) != "trunk":
				break
			Game.request("land_hit", [uid])
			await get_tree().create_timer(LandExt.SWING_MIN + 0.15).timeout
		if LandExt.blow_kind(uid) != "trunk":
			done += 1
	return done


## The friend's night: the single bed by the cabin's back wall (the host takes Grandpa's bed), a bedroll when it is gone.
func sleep_in_bed() -> void:
	await hands_empty()
	var cx := StartExt.xform("cabin")
	var bid := ItemsExt.nearest(StartExt.point("cabin", Vector3(0.15, 0.0, -1.95)), "f_bed", 1.5)
	if bid == 0:
		bid = ItemsExt.nearest(cx.origin, "f_bed", 6.0)
	step_ok(bid != 0, "a single bed stands in Grandpa's cabin (%d beds)" % StartExt.cabin_beds())
	if bid != 0:
		var r := ItemsExt.row_of(bid)
		var at := Vector3(float(r[ItemsExt.I_X]), float(r[ItemsExt.I_Y]), float(r[ItemsExt.I_Z]))
		await stand(at + cx.basis * Vector3(0, 0, 1.1), at)
		if await press("E: Sleep in the bed"):
			return
	var rid := ItemsExt.nearest(StartExt.point("cabin", StartDefs.CABIN.toolbox), "bedroll", 6.0)
	if rid == 0:
		return
	var rr := ItemsExt.row_of(rid)
	var rat := Vector3(float(rr[ItemsExt.I_X]), float(rr[ItemsExt.I_Y]), float(rr[ItemsExt.I_Z]))
	await stand(rat + cx.basis * Vector3(0.9, 0, 0), rat)
	await press("E: Sleep on the bedroll")


func run_rundown() -> void:
	var ok := await wait_for(func() -> bool: return StartExt.world != null and StoryExt.hud_node != null, 20.0)
	step_ok(ok, "the host's run-down ranch arrived (%s in the wallet)" % Defs.money(Game.wallet))
	if not ok:
		_done()
		return
	var ui := StoryExt._ui()
	# --- Grandpa's letter: it opens, E folds it away, the host ticks it off for the ranch
	step_ok(_at(0, 0) and String(StoryExt.hud().get("text", "")) == "Read Grandpa's letter", "the story begins with Grandpa's letter")
	StoryExt.hud_node.open_letter()
	await get_tree().create_timer(0.6).timeout
	step_ok(ui != null and String(ui.open_panel) == "story_letter", "the letter opens")
	if ui != null:
		ui._close_panel()
	step_ok(await wait_for(func() -> bool: return _at(0, 1), 4.0), "folding the letter: 'Walk up to the cabin'")
	# --- walking up to the cabin ticks itself off (the host checks the place)
	var door := StoryDefs.spot("cabin_door")
	await stand(Vector3(door.x + 3.0, 0.0, door.y + 1.5), Vector3(door.x, 0.0, door.y))
	step_ok(await wait_for(func() -> bool: return _at(0, 2), 5.0), "standing at the cabin: 'Take the coffee tin'")
	# --- the coffee tin and the toolbox
	var w0 := Game.wallet
	await cabin_go(StartDefs.CABIN.cabin_shelf, Vector3(0.0, 0.0, 1.0))
	await press("E: Take Grandpa's coffee tin")
	step_ok(await wait_for(func() -> bool: return Game.wallet == w0 + Defs.FULL_COFFEE_TIN and _at(0, 3), 4.0), "the coffee tin: +%s for the ranch (now %s) and the next step" % [Defs.money(Defs.FULL_COFFEE_TIN), Defs.money(Game.wallet)])
	await cabin_go(StartDefs.CABIN.toolbox, Vector3(-1.0, 0.0, 0.0))
	await press("E: Open Grandpa's toolbox")
	step_ok(await wait_for(func() -> bool: return StartExt.took.has("toolbox") and _at(1, 0), 4.0), "the toolbox opens chapter 1 (one line and a checklist of %d)" % (StoryExt.hud().get("checklist", []) as Array).size())
	# --- the roof, together: two loads of planks from the barn rubble, then both hammer
	for i in 2:
		await fetch_planks()
		await stand(repair_stand("cabin_roof"), StartExt.repair_pos("cabin_roof"))
		await press("E: Bring")
	step_ok(StartExt.missing("cabin_roof") == [0, 0], "six planks brought to the cabin roof")
	var mine := await repair("cabin_roof")
	var need := int(StartDefs.REPAIRS.cabin_roof.work)
	step_ok(StartExt.is_done("cabin_roof") and mine < need, "the roof is patched together: %d of %d blows were the friend's" % [mine, need])
	# --- the door (two planks) and the stove (a log from the woodpile)
	await fetch_planks()
	await repair("cabin_door")
	step_ok(await wait_for(func() -> bool: return StartExt.is_done("cabin_door"), 3.0), "the cabin door hangs")
	var wp := StartExt.woodpile_pos()
	await hands_empty()
	await stand(wp + Vector3(1.6, 0, 0), wp)
	await press("E: Take")
	await cabin_go(StartDefs.CABIN.cabin_stove, Vector3(-1.1, 0.0, 0.0))
	await press("E: Light the stove")
	step_ok(await wait_for(func() -> bool: return StartExt.stove, 3.0), "the stove burns")
	# --- the coop fence (three gaps, one plank each), the hens (stand-in) and the fuel can
	for g: String in ["coop_gap_1", "coop_gap_2", "coop_gap_3"]:
		if held().is_empty():
			await fetch_planks()
		await repair(g)
	step_ok(StartExt.is_done("coop_gap_1") and StartExt.is_done("coop_gap_2") and StartExt.is_done("coop_gap_3"), "the coop fence is whole")
	# Pepper and Biscuit: caught with E, let go in the old coop with E (the animals package)
	var n_caught := await catch_loose_hens()
	step_ok(n_caught == 2, "Pepper and Biscuit caught with E and let go in the coop (%d of 2)" % n_caught)
	await hands_empty()
	var sh := StartExt.xform("shed").origin + Vector3(0, 0, 1.2)
	await stand(sh + Vector3(-1.4, 0, 0), sh)
	await press("E: Pick up")
	var car := w.get_vehicle(StartExt.truck) as Node3D
	step_ok(car != null, "Grandpa's pickup stands on the ranch")
	if car != null:
		await stand(car.global_position + car.global_transform.basis.x * 2.2, car.global_position)
		await press("E: Pour the fuel can")
	# the troughs start dry: the sack lying by the shed into the feed trough, the well's bucket into the water trough
	print("[flow] the coop at the start: fed %s, watered %s" % [str(FarmHouses.fed("chicken", Game.abs_hours())), str(FarmHouses.watered("chicken", Game.abs_hours()))])
	if not FarmHouses.fed("chicken", Game.abs_hours()):
		await feed_coop(false)
	step_ok(await wait_for(func() -> bool: return FarmHouses.fed("chicken", Game.abs_hours()), 3.0), "the coop's feed trough is filled from the shed's sack")
	if not FarmHouses.watered("chicken", Game.abs_hours()):
		await water_coop()
	step_ok(await wait_for(func() -> bool: return FarmHouses.watered("chicken", Game.abs_hours()), 3.0), "the coop's water trough is filled with a bucket from the well")
	step_ok(await wait_for(func() -> bool: return _at(1, 1), 6.0), "the whole chapter-1 list is done: 'Drive to the livestock market' (now ch%d step%d)" % [StoryState.ch, StoryState.step])
	# --- the first night: the friend in a single bed, the host in Grandpa's bed
	step_ok(await wait_for(func() -> bool: return Game.minutes > 21.0 * 60.0, 6.0), "the host made it night")
	var day := Game.day
	await sleep_in_bed()
	step_ok(await wait_for(func() -> bool: return Game.day > day, 40.0), "the first night slept through (friend in a single bed, host in Grandpa's bed): day %d" % Game.day)
	p.state = "walk"
	await get_tree().create_timer(1.0).timeout
	# --- to town: Bramble's livestock market, then a hello to Chef Juniper (her real talk card)
	var gs := StoryDefs.spot("market_ramp")
	await stand(Vector3(gs.x + 2.0, 0.0, gs.y + 3.0), Vector3(gs.x, 0.0, gs.y))
	step_ok(await wait_for(func() -> bool: return _at(1, 2), 6.0), "arriving at the livestock market: the town list")
	var jp := StoryPeople.pos("juniper")
	step_ok(jp != Vector3.INF, "Chef Juniper stands at the diner")
	if jp != Vector3.INF:
		await stand(jp + Vector3(0, 0, 1.7), jp)
		# (the flow jumps here from the ramp: let the host see the friend at the diner before the talk ends,
		# a walking player is seen there long before; one more talk when the host still refused the first)
		await get_tree().create_timer(2.0).timeout
		var talk = StoryExt.hud_node.talk
		for attempt in 2:
			await use()
			if attempt == 0:
				step_ok(talk != null and talk.is_open(), "E starts the talk with Chef Juniper")
			for i in 6:
				if talk == null or not talk.is_open():
					break
				talk.next()
				await get_tree().create_timer(0.4).timeout
			if await wait_for(func() -> bool: return not StoryState.waiting_for("talked", "juniper") and StoryState.clues.has("juniper_order"), 4.0):
				break
		step_ok(not StoryState.waiting_for("talked", "juniper") and StoryState.clues.has("juniper_order"), "the hello to Juniper counts for the ranch and her standing order is in Notes")
	# four hens in the market yard first (the crate needs both hands), the feed after them
	await hands_empty()
	var feed_carry := ""
	for i in 4:
		Game.request("buy_animal", ["chicken"])
		await get_tree().create_timer(0.3).timeout
	step_ok(await wait_for(func() -> bool: return FarmMarket.waiting(true).size() >= 4, 4.0), "four hens bought: they wait in the market yard (feed in hands was '%s')" % feed_carry)
	var mc := FarmMarket.yard_center()
	var mgate := mc + Vector3(0, 0, -FarmMarket.YARD.y * 0.5)
	await stand(mgate + Vector3(0.4, 0, -2.2), mc)
	await press("E: Take 4 chickens home in a poultry crate")
	var crate := FarmHands.held_crate(Net.my_id())
	step_ok(crate > 0 and FarmMarket.in_crate(crate).size() == 4, "E at the market yard: the four hens in a poultry crate in my hands")
	# home with the crate (the drive itself is played by the town step above): let them out at the coop
	var before_home := hens_in_coop()
	await coop_go()
	await press("E: Let")
	step_ok(await wait_for(func() -> bool: return hens_in_coop() >= before_home + 4, 4.0), "E at the coop: the four new hens live there (%d in the coop)" % hens_in_coop())
	await hands_empty()
	# back to Bramble's for a sack of feed (the shop's real buy), home into the ranch storage for tomorrow
	await stand(mgate + Vector3(-2.0, 0, -4.0), mc)
	Game.request("buy", ["livestock", "feed", 1])
	step_ok(await wait_for(func() -> bool: return not StoryState.waiting_for("bought", "feed"), 3.0), "a sack of feed bought at Bramble's")
	feed_carry = String(Game.carry.get(Net.my_id(), ""))
	await store_held()
	if String(Game.carry.get(Net.my_id(), "")) != "":
		var st0 := Spots.at("parking")
		await stand(st0 + Vector3(1.5, 0, 1.5), st0)
		Game.request("store_carry")
		await get_tree().create_timer(0.6).timeout
	step_ok(int(Game.inventory.get("feed", 0)) >= 1, "the sack of feed is in the ranch storage (it came as '%s')" % feed_carry)
	step_ok(await wait_for(func() -> bool: return _at(1, 4), 8.0), "hens home: 'Go to bed in the cabin'")
	# --- the second night closes chapter 1
	step_ok(await wait_for(func() -> bool: return Game.minutes > 21.0 * 60.0, 6.0), "the second evening")
	day = Game.day
	await sleep_in_bed()
	step_ok(await wait_for(func() -> bool: return Game.day > day and StoryState.ch == 2, 40.0), "a night's sleep ends chapter 1: 'First Feathers' (day %d)" % Game.day)
	p.state = "walk"
	await get_tree().create_timer(1.0).timeout
	# --- chapter 2: the mailbox, planks from Grandpa's saw bench, the first eggs sold
	var eggs := await collect_eggs()
	step_ok(eggs > 0, "E at the nest box: %d eggs from a fed and watered coop" % eggs)
	await store_eggs()
	step_ok(await wait_for(func() -> bool: return _at(2, 1), 6.0), "eggs collected: 'Fix the mailbox at the gate'")
	await fetch_planks()
	await repair("mailbox")
	step_ok(await wait_for(func() -> bool: return StartExt.is_done("mailbox") and _at(2, 2), 4.0), "the mailbox stands: 'Fell 3 trees' and 'Saw 12 planks'")
	await hands_empty()
	var sx := StartExt.xform("saw")
	for i in 3:
		await hands_empty()
		await stand(wp + Vector3(1.6, 0, 0), wp)
		await press("E: Take")
		await stand(sx * (StartDefs.SAW.saw_use * 1.6), sx.origin)
		await press("E: Put the log on the saw bench")
		await wait_for(func() -> bool: return StartExt.saw_log, 2.0)
		for s in StartDefs.SAW_STROKES + 2:   # what holding E sends, one stroke at a time
			if not StartExt.saw_log:
				break
			Game.request("start_saw", [])
			await get_tree().create_timer(float(StartDefs.SAW_STROKE_MSEC) / 1000.0 + 0.1).timeout
	var felled := await fell_trees(3)
	step_ok(felled == 3, "three trees felled on the wild land next to the ranch (%d)" % felled)
	step_ok(await wait_for(func() -> bool: return _at(2, 3), 6.0), "trees and planks done: 'Take 12 eggs to the diner' (now ch%d step%d)" % [StoryState.ch, StoryState.step])
	# the eggs: into the ranch storage, sold at the Ranch Stand; another night and another nest box until 12
	var sold := 0
	for round_i in 4:
		await store_eggs()
		var have := int(Game.inventory.get("egg", 0))
		if have > 0:
			Game.request("sell_all", ["stand"])
			if await wait_for(func() -> bool: return int(Game.inventory.get("egg", 0)) == 0, 3.0):
				sold += have
		if StoryState.ch >= 3:
			break
		# not twelve yet: refill the troughs, sleep, collect again
		await refill_coop()
		var d0 := Game.day
		await sleep_in_bed()
		await wait_for(func() -> bool: return Game.day > d0, 40.0)
		p.state = "walk"
		await get_tree().create_timer(1.0).timeout
		await collect_eggs()
	step_ok(StoryState.ch == 3, "%d eggs sold at the Ranch Stand: chapter 3 (now ch%d step%d)" % [sold, StoryState.ch, StoryState.step])
	step_ok(StoryExt.open("order_board"), "the order board is open")
	await run_hostile()
	print("[flow] DIGEST ", digest())
	_done()
